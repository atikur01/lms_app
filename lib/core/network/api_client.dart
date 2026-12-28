import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../errors/api_error.dart';
import '../errors/error_codes.dart';
import '../storage/secure_token_storage.dart';
import 'api_response.dart';
import 'connectivity_service.dart';
import 'token_refresh_manager.dart';

class ApiClient {
  ApiClient({
    required this._tokenStorage,
    required this._refreshManager,
    required this._connectivityService,
  }) : _dio = Dio(
         BaseOptions(
           baseUrl: AppConfig.baseUrl,
           connectTimeout: AppConfig.connectTimeout,
           receiveTimeout: AppConfig.receiveTimeout,
           sendTimeout: AppConfig.sendTimeout,
           headers: {'Accept': 'application/json'},
         ),
       ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final skipAuth = options.extra['skipAuth'] == true;
          if (!skipAuth) {
            var tokens = await _tokenStorage.read();
            if (tokens != null && tokens.isExpiringSoon) {
              tokens = await _refreshManager.refreshOnce() ?? tokens;
            }
            if (tokens != null && tokens.accessToken.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final data = error.response?.data;
          final isRetried = error.requestOptions.extra['authRetried'] == true;
          final skipAuth = error.requestOptions.extra['skipAuth'] == true;

          String? code;
          if (data is Map<String, dynamic>) {
            final errMap = data['error'];
            if (errMap is Map<String, dynamic>) {
              code = errMap['code']?.toString();
            }
          }

          if (!skipAuth && status == 401 && code == ErrorCodes.tokenExpired && !isRetried) {
            final refreshed = await _refreshManager.refreshOnce();
            if (refreshed != null) {
              final opts = error.requestOptions;
              opts.extra['authRetried'] = true;
              opts.headers['Authorization'] = 'Bearer ${refreshed.accessToken}';
              try {
                final retryResponse = await _dio.fetch<dynamic>(opts);
                return handler.resolve(retryResponse);
              } on DioException catch (retryErr) {
                return handler.next(retryErr);
              }
            }
          }

          if (!skipAuth && code != null && ErrorCodes.forceLogoutCodes.contains(code)) {
            await _tokenStorage.clear();
            _refreshManager.notifyForceLogout();
          }

          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  final SecureTokenStorage _tokenStorage;
  final TokenRefreshManager _refreshManager;
  final ConnectivityService _connectivityService;

  Dio get rawDio => _dio;

  Future<T> getData<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic data) parser,
    bool skipAuth = false,
    int maxRetries = 2,
  }) async {
    final json = await _executeWithRetry(
      () => _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: _cleanParams(queryParameters),
        options: Options(extra: {'skipAuth': skipAuth}),
      ),
      maxRetries: maxRetries,
    );
    return parser(json['data']);
  }

  Future<PaginatedData<T>> getPaginated<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    required T Function(Map<String, dynamic> item) fromJson,
    int maxRetries = 2,
  }) async {
    final json = await _executeWithRetry(
      () => _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: _cleanParams(queryParameters),
      ),
      maxRetries: maxRetries,
    );
    final rawList = json['data'];
    final items = rawList is List
        ? rawList
              .whereType<Map>()
              .map((e) => fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : <T>[];
    final metaMap = json['meta'];
    final meta = metaMap is Map
        ? PageMeta.fromJson(Map<String, dynamic>.from(metaMap))
        : PageMeta(
            page: 1,
            limit: items.length,
            total: items.length,
            totalPages: 1,
            hasNext: false,
            hasPrev: false,
          );
    return PaginatedData(items: items, meta: meta);
  }

  Future<CursorData<T>> getCursorList<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    required T Function(Map<String, dynamic> item) fromJson,
    int maxRetries = 1,
  }) async {
    final json = await _executeWithRetry(
      () => _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: _cleanParams(queryParameters),
      ),
      maxRetries: maxRetries,
    );
    final rawList = json['data'];
    final items = rawList is List
        ? rawList
              .whereType<Map>()
              .map((e) => fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : <T>[];
    final metaMap = json['meta'];
    final meta = metaMap is Map
        ? CursorMeta.fromJson(Map<String, dynamic>.from(metaMap))
        : const CursorMeta(nextCursor: null, hasMore: false);
    return CursorData(items: items, meta: meta);
  }

  Future<T> postData<T>(
    String path, {
    dynamic body,
    required T Function(dynamic data) parser,
    bool skipAuth = false,
    int maxRetries = 0,
  }) async {
    final json = await _executeWithRetry(
      () => _dio.post<Map<String, dynamic>>(
        path,
        data: body,
        options: Options(extra: {'skipAuth': skipAuth}),
      ),
      maxRetries: maxRetries,
    );
    return parser(json['data']);
  }

  Future<T> putData<T>(
    String path, {
    dynamic body,
    required T Function(dynamic data) parser,
  }) async {
    final json = await _executeWithRetry(
      () => _dio.put<Map<String, dynamic>>(path, data: body),
      maxRetries: 0,
    );
    return parser(json['data']);
  }

  Future<T> patchData<T>(
    String path, {
    dynamic body,
    required T Function(dynamic data) parser,
  }) async {
    final json = await _executeWithRetry(
      () => _dio.patch<Map<String, dynamic>>(path, data: body),
      maxRetries: 0,
    );
    return parser(json['data']);
  }

  Future<void> delete(String path, {dynamic body}) async {
    await _ensureOnline();
    try {
      await _dio.delete<dynamic>(path, data: body);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> postNoContent(String path, {dynamic body, bool skipAuth = false}) async {
    await _ensureOnline();
    try {
      await _dio.post<dynamic>(
        path,
        data: body,
        options: Options(extra: {'skipAuth': skipAuth}),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<T> uploadMultipart<T>(
    String path, {
    required FormData formData,
    required T Function(dynamic data) parser,
    ProgressCallback? onSendProgress,
  }) async {
    await _ensureOnline();
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        path,
        data: formData,
        onSendProgress: onSendProgress,
      );
      final data = response.data;
      if (data == null || data['success'] != true) {
        if (data != null) {
          throw AppException.fromJson(data, statusCode: response.statusCode);
        }
        throw const AppException(
          code: ErrorCodes.uploadError,
          message: 'Upload failed',
        );
      }
      return parser(data['data']);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Map<String, dynamic>> _executeWithRetry(
    Future<Response<Map<String, dynamic>>> Function() request, {
    required int maxRetries,
  }) async {
    await _ensureOnline();
    var attempt = 0;
    while (true) {
      try {
        final response = await request();
        final data = response.data;
        if (data == null) {
          throw const AppException(
            code: ErrorCodes.unknown,
            message: 'Empty response from server',
          );
        }
        if (data['success'] == false) {
          throw AppException.fromJson(data, statusCode: response.statusCode);
        }
        return data;
      } on DioException catch (e) {
        final mapped = _mapDioError(e);
        final canRetry =
            attempt < maxRetries &&
            (mapped.code == ErrorCodes.timeout ||
                mapped.code == ErrorCodes.networkError ||
                (mapped.statusCode != null && mapped.statusCode! >= 500));
        if (!canRetry) throw mapped;
        final backoffMs = 500 * (1 << attempt);
        await Future<void>.delayed(Duration(milliseconds: backoffMs));
        attempt++;
      }
    }
  }

  Future<void> _ensureOnline() async {
    if (!_connectivityService.isOnline) {
      final nowOnline = await _connectivityService.checkNow();
      if (!nowOnline) {
        throw const AppException(
          code: ErrorCodes.offline,
          message: 'No internet connection',
        );
      }
    }
  }

  AppException _mapDioError(DioException e) {
    final statusCode = e.response?.statusCode;
    final retryAfterHeader = e.response?.headers.value('retry-after');
    final retryAfterSeconds = retryAfterHeader != null
        ? int.tryParse(retryAfterHeader)
        : null;

    final data = e.response?.data;
    if (data is Map<String, dynamic>) {
      return AppException.fromJson(
        data,
        statusCode: statusCode,
        retryAfterSeconds: retryAfterSeconds,
      );
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return AppException(
          code: ErrorCodes.timeout,
          message: 'Connection timed out',
          statusCode: statusCode,
        );
      case DioExceptionType.connectionError:
        return AppException(
          code: e.error is SocketException
              ? ErrorCodes.offline
              : ErrorCodes.networkError,
          message: 'Unable to reach server',
          statusCode: statusCode,
        );
      default:
        return AppException(
          code: ErrorCodes.unknown,
          message: e.message ?? 'Unexpected network error',
          statusCode: statusCode,
          retryAfterSeconds: retryAfterSeconds,
        );
    }
  }

  Map<String, dynamic>? _cleanParams(Map<String, dynamic>? params) {
    if (params == null) return null;
    final cleaned = <String, dynamic>{};
    for (final entry in params.entries) {
      final value = entry.value;
      if (value != null && value.toString().isNotEmpty) {
        cleaned[entry.key] = value;
      }
    }
    return cleaned.isEmpty ? null : cleaned;
  }
}
