import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/config/app_config.dart';
import 'package:lms_app/core/errors/api_error.dart';
import 'package:lms_app/core/errors/error_codes.dart';
import 'package:lms_app/core/network/api_client.dart';
import 'package:lms_app/core/network/token_refresh_manager.dart';
import 'package:lms_app/core/storage/secure_token_storage.dart';

import '../helpers/fake_http_adapter.dart';
import '../helpers/test_doubles.dart';

void main() {
  late InMemoryTokenStorage tokenStorage;
  late FakeConnectivityService connectivity;
  late int invalidatedCount;
  late List<String> refreshedTokens;

  setUp(() {
    tokenStorage = InMemoryTokenStorage();
    connectivity = FakeConnectivityService(initialOnline: true);
    invalidatedCount = 0;
    refreshedTokens = [];
  });

  tearDown(() {
    connectivity.dispose();
  });

  TokenRefreshManager buildRefreshManager(FakeHttpClientAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: AppConfig.baseUrl))
      ..httpClientAdapter = adapter;
    return TokenRefreshManager(
      tokenStorage: tokenStorage,
      onSessionInvalidated: () => invalidatedCount++,
      onTokenRefreshed: (t) => refreshedTokens.add(t.accessToken),
      refreshDio: dio,
    );
  }

  group('TokenRefreshManager (single-flight & rotation)', () {
    test('coalesces 10 concurrent refresh calls into exactly 1 HTTP request', () async {
      tokenStorage.stored = StoredTokens(
        accessToken: 'old-access',
        refreshToken: 'old-refresh',
        sessionId: 'sess-1',
        accessTokenExpiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );

      final adapter = FakeHttpClientAdapter((options, body) async {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {
            'accessToken': 'new-access',
            'refreshToken': 'new-refresh',
            'sessionId': 'sess-1',
            'accessTokenExpiresAt':
                DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
          },
        });
      });

      final manager = buildRefreshManager(adapter);
      final results = await Future.wait(
        List.generate(10, (_) => manager.refreshOnce()),
      );

      expect(adapter.requests.length, 1);
      expect(adapter.requests.first.path, '/auth/refresh');
      for (final result in results) {
        expect(result?.accessToken, 'new-access');
        expect(result?.refreshToken, 'new-refresh');
      }
      expect(tokenStorage.stored?.refreshToken, 'new-refresh');
      expect(tokenStorage.saveCalls, 1);
      expect(refreshedTokens, ['new-access']);
      expect(invalidatedCount, 0);
    });

    test('clears tokens and invalidates session on REFRESH_TOKEN_REUSED', () async {
      tokenStorage.stored = const StoredTokens(
        accessToken: 'old-access',
        refreshToken: 'reused-refresh',
        sessionId: 'sess-1',
        accessTokenExpiresAt: null,
      );

      final adapter = FakeHttpClientAdapter((options, body) async {
        return FakeHttpClientAdapter.jsonResponse(
          {
            'success': false,
            'error': {
              'code': ErrorCodes.refreshTokenReused,
              'message': 'Token reused',
              'requestId': 'r1',
            },
          },
          statusCode: 401,
        );
      });

      final manager = buildRefreshManager(adapter);
      final result = await manager.refreshOnce();

      expect(result, isNull);
      expect(tokenStorage.stored, isNull);
      expect(tokenStorage.clearCalls, 1);
      expect(invalidatedCount, 1);
    });

    test('preserves tokens on transient 500 error during refresh', () async {
      tokenStorage.stored = const StoredTokens(
        accessToken: 'old-access',
        refreshToken: 'valid-refresh',
        sessionId: 'sess-1',
        accessTokenExpiresAt: null,
      );

      final adapter = FakeHttpClientAdapter((options, body) async {
        return FakeHttpClientAdapter.jsonResponse(
          {
            'success': false,
            'error': {
              'code': ErrorCodes.internalError,
              'message': 'Server down',
              'requestId': 'r2',
            },
          },
          statusCode: 500,
        );
      });

      final manager = buildRefreshManager(adapter);
      final result = await manager.refreshOnce();

      expect(result, isNull);
      expect(tokenStorage.stored?.refreshToken, 'valid-refresh');
      expect(invalidatedCount, 0);
    });

    test('invalidates session immediately when no stored tokens exist', () async {
      final adapter = FakeHttpClientAdapter(
        (_, _) async => FakeHttpClientAdapter.jsonResponse({'success': true}),
      );
      final manager = buildRefreshManager(adapter);
      final result = await manager.refreshOnce();

      expect(result, isNull);
      expect(adapter.requests, isEmpty);
      expect(invalidatedCount, 1);
    });
  });

  group('ApiClient (interceptors, retry, error mapping)', () {
    test('refreshes once on TOKEN_EXPIRED and replays original request with new token', () async {
      tokenStorage.stored = StoredTokens(
        accessToken: 'expired-token',
        refreshToken: 'refresh-1',
        sessionId: 'sess-1',
        accessTokenExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );

      final refreshAdapter = FakeHttpClientAdapter((_, _) async {
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {
            'accessToken': 'fresh-token',
            'refreshToken': 'refresh-2',
            'sessionId': 'sess-1',
            'accessTokenExpiresAt':
                DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
          },
        });
      });

      var attempt = 0;
      final apiAdapter = FakeHttpClientAdapter((options, body) async {
        attempt++;
        if (attempt == 1) {
          expect(options.headers['Authorization'], 'Bearer expired-token');
          return FakeHttpClientAdapter.jsonResponse(
            {
              'success': false,
              'error': {
                'code': ErrorCodes.tokenExpired,
                'message': 'Expired',
                'requestId': 'r-exp',
              },
            },
            statusCode: 401,
          );
        }
        expect(options.headers['Authorization'], 'Bearer fresh-token');
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'id': 'u-1'},
        });
      });

      final client = ApiClient(
        tokenStorage: tokenStorage,
        refreshManager: buildRefreshManager(refreshAdapter),
        connectivityService: connectivity,
      )..rawDio.httpClientAdapter = apiAdapter;

      final id = await client.getData<String>(
        '/me',
        parser: (d) => (d as Map)['id'] as String,
      );

      expect(id, 'u-1');
      expect(refreshAdapter.requests.length, 1);
      expect(apiAdapter.requests.length, 2);
    });

    test('does not infinite-loop if retried request also returns TOKEN_EXPIRED', () async {
      tokenStorage.stored = StoredTokens(
        accessToken: 'bad-token',
        refreshToken: 'refresh-1',
        sessionId: 'sess-1',
        accessTokenExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );

      final refreshAdapter = FakeHttpClientAdapter((_, _) async {
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {
            'accessToken': 'still-bad',
            'refreshToken': 'refresh-2',
            'sessionId': 'sess-1',
            'accessTokenExpiresAt':
                DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
          },
        });
      });

      final apiAdapter = FakeHttpClientAdapter((_, _) async {
        return FakeHttpClientAdapter.jsonResponse(
          {
            'success': false,
            'error': {
              'code': ErrorCodes.tokenExpired,
              'message': 'Still expired',
              'requestId': 'r-loop',
            },
          },
          statusCode: 401,
        );
      });

      final client = ApiClient(
        tokenStorage: tokenStorage,
        refreshManager: buildRefreshManager(refreshAdapter),
        connectivityService: connectivity,
      )..rawDio.httpClientAdapter = apiAdapter;

      await expectLater(
        client.getData<void>('/me', parser: (_) {}),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', ErrorCodes.tokenExpired),
        ),
      );
      expect(refreshAdapter.requests.length, 1);
      expect(apiAdapter.requests.length, 2);
    });

    test('retries GET on transient 500 with backoff and succeeds', () async {
      var calls = 0;
      final apiAdapter = FakeHttpClientAdapter((options, body) async {
        calls++;
        if (calls == 1) {
          return FakeHttpClientAdapter.jsonResponse(
            {
              'success': false,
              'error': {
                'code': ErrorCodes.internalError,
                'message': 'Temporary outage',
                'requestId': 'r500',
              },
            },
            statusCode: 500,
          );
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': ['ok'],
        });
      });

      final client = ApiClient(
        tokenStorage: tokenStorage,
        refreshManager: buildRefreshManager(apiAdapter),
        connectivityService: connectivity,
      )..rawDio.httpClientAdapter = apiAdapter;

      final data = await client.getData<List<dynamic>>(
        '/courses',
        skipAuth: true,
        parser: (d) => d as List<dynamic>,
      );

      expect(data, ['ok']);
      expect(calls, 2);
    });

    test('parses Retry-After header for 429 RATE_LIMITED and skips empty query params', () async {
      final apiAdapter = FakeHttpClientAdapter((options, body) async {
        expect(options.queryParameters.containsKey('empty'), isFalse);
        expect(options.queryParameters.containsKey('nullKey'), isFalse);
        expect(options.queryParameters['q'], 'flutter');
        return FakeHttpClientAdapter.jsonResponse(
          {
            'success': false,
            'error': {
              'code': ErrorCodes.rateLimited,
              'message': 'Slow down',
              'requestId': 'r429',
            },
          },
          statusCode: 429,
          headers: {
            'retry-after': ['12'],
          },
        );
      });

      final client = ApiClient(
        tokenStorage: tokenStorage,
        refreshManager: buildRefreshManager(apiAdapter),
        connectivityService: connectivity,
      )..rawDio.httpClientAdapter = apiAdapter;

      await expectLater(
        client.getData<void>(
          '/courses',
          skipAuth: true,
          queryParameters: {'q': 'flutter', 'empty': '', 'nullKey': null},
          parser: (_) {},
        ),
        throwsA(
          isA<AppException>()
              .having((e) => e.code, 'code', ErrorCodes.rateLimited)
              .having((e) => e.retryAfterSeconds, 'retryAfter', 12),
        ),
      );
    });

    test('throws OFFLINE without issuing HTTP call when disconnected', () async {
      connectivity.setOnline(false);
      final apiAdapter = FakeHttpClientAdapter(
        (_, _) async => FakeHttpClientAdapter.jsonResponse({'success': true}),
      );
      final client = ApiClient(
        tokenStorage: tokenStorage,
        refreshManager: buildRefreshManager(apiAdapter),
        connectivityService: connectivity,
      )..rawDio.httpClientAdapter = apiAdapter;

      await expectLater(
        client.getData<void>('/courses', parser: (_) {}),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', ErrorCodes.offline),
        ),
      );
      expect(apiAdapter.requests, isEmpty);
    });

    test('maps SocketException to OFFLINE and 204 delete cleanly', () async {
      final apiAdapter = FakeHttpClientAdapter((options, body) async {
        if (options.method == 'DELETE') {
          return FakeHttpClientAdapter.emptyResponse(statusCode: 204);
        }
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException('No route to host'),
        );
      });

      final client = ApiClient(
        tokenStorage: tokenStorage,
        refreshManager: buildRefreshManager(apiAdapter),
        connectivityService: connectivity,
      )..rawDio.httpClientAdapter = apiAdapter;

      await client.delete('/courses/1/bookmark');

      await expectLater(
        client.postData<void>(
          '/auth/login',
          skipAuth: true,
          body: jsonEncode({}),
          parser: (_) {},
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', ErrorCodes.offline),
        ),
      );
    });

    test('forces logout when server responds with SESSION_REVOKED', () async {
      tokenStorage.stored = StoredTokens(
        accessToken: 'revoked-token',
        refreshToken: 'refresh-1',
        sessionId: 'sess-1',
        accessTokenExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );

      final apiAdapter = FakeHttpClientAdapter((_, _) async {
        return FakeHttpClientAdapter.jsonResponse(
          {
            'success': false,
            'error': {
              'code': ErrorCodes.sessionRevoked,
              'message': 'Revoked',
              'requestId': 'r-rev',
            },
          },
          statusCode: 401,
        );
      });

      final client = ApiClient(
        tokenStorage: tokenStorage,
        refreshManager: buildRefreshManager(apiAdapter),
        connectivityService: connectivity,
      )..rawDio.httpClientAdapter = apiAdapter;

      await expectLater(
        client.getData<void>('/me', parser: (_) {}),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', ErrorCodes.sessionRevoked),
        ),
      );
      expect(tokenStorage.stored, isNull);
      expect(invalidatedCount, 1);
    });
  });
}
