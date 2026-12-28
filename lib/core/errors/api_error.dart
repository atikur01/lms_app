import 'error_codes.dart';

class FieldError {
  const FieldError({required this.field, required this.message});

  final String field;
  final String message;

  factory FieldError.fromJson(Map<String, dynamic> json) {
    return FieldError(
      field: (json['field'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
    );
  }
}

class AppException implements Exception {
  const AppException({
    required this.code,
    required this.message,
    this.statusCode,
    this.requestId,
    this.details,
    this.retryAfterSeconds,
  });

  final String code;
  final String message;
  final int? statusCode;
  final String? requestId;
  final dynamic details;
  final int? retryAfterSeconds;

  bool get isOfflineOrNetwork =>
      code == ErrorCodes.offline ||
      code == ErrorCodes.networkError ||
      code == ErrorCodes.timeout;

  bool get isRetryable =>
      isOfflineOrNetwork ||
      code == ErrorCodes.internalError ||
      code == ErrorCodes.paymentGatewayError ||
      code == ErrorCodes.rateLimited ||
      (statusCode != null && statusCode! >= 500);

  bool get shouldForceLogout => ErrorCodes.forceLogoutCodes.contains(code);

  List<FieldError> get fieldErrors {
    final raw = details;
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => FieldError.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Map<String, dynamic>? get conflictCurrentRecord {
    if (details is Map<String, dynamic>) {
      final current = (details as Map<String, dynamic>)['current'];
      if (current is Map<String, dynamic>) {
        return current;
      }
    }
    return null;
  }

  String get userFriendlyMessage {
    switch (code) {
      case ErrorCodes.offline:
        return 'You are offline. Reconnect to the internet to complete this action.';
      case ErrorCodes.timeout:
        return 'The connection took too long. Please check your signal and try again.';
      case ErrorCodes.networkError:
        return 'Unable to reach the server. Your offline study data remains safe.';
      case ErrorCodes.rateLimited:
        final wait = retryAfterSeconds;
        return wait != null
            ? 'Too many requests. Please try again in $wait seconds.'
            : 'Too many requests. Please wait a moment and try again.';
      case ErrorCodes.mediaUrlExpired:
        return 'Playback link expired. Refreshing stream...';
      case ErrorCodes.featureNotConfigured:
        return 'This feature is temporarily unavailable.';
      default:
        return message.isNotEmpty
            ? message
            : 'Something went wrong. Please try again.';
    }
  }

  factory AppException.fromJson(
    Map<String, dynamic> json, {
    int? statusCode,
    int? retryAfterSeconds,
  }) {
    final err = json['error'];
    if (err is Map<String, dynamic>) {
      return AppException(
        code: (err['code'] ?? ErrorCodes.unknown).toString(),
        message: (err['message'] ?? 'Request failed').toString(),
        statusCode: statusCode,
        requestId: err['requestId']?.toString(),
        details: err['details'],
        retryAfterSeconds: retryAfterSeconds,
      );
    }
    return AppException(
      code: ErrorCodes.unknown,
      message: (json['message'] ?? 'Unexpected error occurred').toString(),
      statusCode: statusCode,
      retryAfterSeconds: retryAfterSeconds,
    );
  }

  @override
  String toString() => 'AppException($code, $statusCode): $message';
}
