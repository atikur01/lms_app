import 'dart:async';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../errors/api_error.dart';
import '../storage/secure_token_storage.dart';

class TokenRefreshManager {
  TokenRefreshManager({
    required this._tokenStorage,
    required this._onSessionInvalidated,
    this._onTokenRefreshed,
    Dio? refreshDio,
  }) : _refreshDio =
           refreshDio ??
           Dio(
             BaseOptions(
               baseUrl: AppConfig.baseUrl,
               connectTimeout: AppConfig.connectTimeout,
               receiveTimeout: AppConfig.receiveTimeout,
               sendTimeout: AppConfig.sendTimeout,
               headers: {'Content-Type': 'application/json'},
             ),
           );

  final SecureTokenStorage _tokenStorage;
  final void Function() _onSessionInvalidated;
  final void Function(StoredTokens tokens)? _onTokenRefreshed;
  final Dio _refreshDio;

  Completer<StoredTokens?>? _activeRefresh;

  Future<StoredTokens?> refreshOnce() {
    final ongoing = _activeRefresh;
    if (ongoing != null) return ongoing.future;

    final completer = Completer<StoredTokens?>();
    _activeRefresh = completer;

    _performRefresh()
        .then((tokens) {
          completer.complete(tokens);
        })
        .catchError((Object _) {
          completer.complete(null);
        })
        .whenComplete(() {
          _activeRefresh = null;
        });

    return completer.future;
  }

  Future<StoredTokens?> _performRefresh() async {
    final current = await _tokenStorage.read();
    if (current == null || current.refreshToken.isEmpty) {
      _onSessionInvalidated();
      return null;
    }

    try {
      final response = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': current.refreshToken},
      );
      final body = response.data;
      if (body == null || body['success'] != true || body['data'] is! Map) {
        return null;
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final updated = StoredTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
        sessionId: (data['sessionId'] as String?) ?? current.sessionId,
        accessTokenExpiresAt: DateTime.tryParse(
          (data['accessTokenExpiresAt'] as String?) ?? '',
        ),
      );
      await _tokenStorage.save(updated);
      _onTokenRefreshed?.call(updated);
      return updated;
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map<String, dynamic>) {
        final appErr = AppException.fromJson(
          data,
          statusCode: e.response?.statusCode,
        );
        if (appErr.shouldForceLogout || e.response?.statusCode == 401) {
          await _tokenStorage.clear();
          _onSessionInvalidated();
        }
      }
      return null;
    }
  }

  void notifyForceLogout() {
    _onSessionInvalidated();
  }
}
