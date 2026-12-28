abstract final class ErrorCodes {
  static const String invalidJson = 'INVALID_JSON';
  static const String uploadError = 'UPLOAD_ERROR';
  static const String invalidCursor = 'INVALID_CURSOR';
  static const String tokenExpired = 'TOKEN_EXPIRED';
  static const String tokenMissing = 'TOKEN_MISSING';
  static const String tokenInvalid = 'TOKEN_INVALID';
  static const String sessionRevoked = 'SESSION_REVOKED';
  static const String refreshTokenInvalid = 'REFRESH_TOKEN_INVALID';
  static const String refreshTokenReused = 'REFRESH_TOKEN_REUSED';
  static const String invalidCredentials = 'INVALID_CREDENTIALS';
  static const String mediaUrlExpired = 'MEDIA_URL_EXPIRED';
  static const String googleTokenInvalid = 'GOOGLE_TOKEN_INVALID';
  static const String paymentRequired = 'PAYMENT_REQUIRED';
  static const String forbidden = 'FORBIDDEN';
  static const String notEnrolled = 'NOT_ENROLLED';
  static const String accountDisabled = 'ACCOUNT_DISABLED';
  static const String notFound = 'NOT_FOUND';
  static const String revisionConflict = 'REVISION_CONFLICT';
  static const String emailTaken = 'EMAIL_TAKEN';
  static const String idTaken = 'ID_TAKEN';
  static const String invalidStateTransition = 'INVALID_STATE_TRANSITION';
  static const String noAttemptsLeft = 'NO_ATTEMPTS_LEFT';
  static const String attemptClosed = 'ATTEMPT_CLOSED';
  static const String alreadyGraded = 'ALREADY_GRADED';
  static const String alreadyEnrolled = 'ALREADY_ENROLLED';
  static const String courseIsFree = 'COURSE_IS_FREE';
  static const String courseNotCompleted = 'COURSE_NOT_COMPLETED';
  static const String fileTooLarge = 'FILE_TOO_LARGE';
  static const String payloadTooLarge = 'PAYLOAD_TOO_LARGE';
  static const String unsupportedMedia = 'UNSUPPORTED_MEDIA';
  static const String validationError = 'VALIDATION_ERROR';
  static const String courseEmpty = 'COURSE_EMPTY';
  static const String invalidMedia = 'INVALID_MEDIA';
  static const String invalidOrder = 'INVALID_ORDER';
  static const String codeInvalid = 'CODE_INVALID';
  static const String rateLimited = 'RATE_LIMITED';
  static const String internalError = 'INTERNAL_ERROR';
  static const String paymentGatewayError = 'PAYMENT_GATEWAY_ERROR';
  static const String featureNotConfigured = 'FEATURE_NOT_CONFIGURED';
  static const String networkError = 'NETWORK_ERROR';
  static const String offline = 'OFFLINE';
  static const String timeout = 'TIMEOUT';
  static const String unknown = 'UNKNOWN';

  static const Set<String> forceLogoutCodes = {
    tokenMissing,
    tokenInvalid,
    sessionRevoked,
    refreshTokenInvalid,
    refreshTokenReused,
  };
}
