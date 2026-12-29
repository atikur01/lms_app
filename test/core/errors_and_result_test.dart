import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/errors/api_error.dart';
import 'package:lms_app/core/errors/error_codes.dart';
import 'package:lms_app/core/errors/result.dart';

void main() {
  group('AppException', () {
    test('parses structured backend error payload with field validation details', () {
      final ex = AppException.fromJson(
        {
          'success': false,
          'error': {
            'code': ErrorCodes.validationError,
            'message': 'Some fields are invalid',
            'requestId': 'req-42',
            'details': [
              {'field': 'email', 'message': 'Invalid email address'},
              {'field': 'password', 'message': 'Too short'},
            ],
          },
        },
        statusCode: 422,
      );

      expect(ex.code, ErrorCodes.validationError);
      expect(ex.statusCode, 422);
      expect(ex.requestId, 'req-42');
      expect(ex.fieldErrors.length, 2);
      expect(ex.fieldErrors.first.field, 'email');
      expect(ex.fieldErrors.first.message, 'Invalid email address');
      expect(ex.conflictCurrentRecord, isNull);
      expect(ex.isOfflineOrNetwork, isFalse);
      expect(ex.isRetryable, isFalse);
      expect(ex.shouldForceLogout, isFalse);
    });

    test('parses revision conflict current record payload', () {
      final ex = AppException.fromJson(
        {
          'success': false,
          'error': {
            'code': ErrorCodes.revisionConflict,
            'message': 'Record changed on server',
            'requestId': 'req-99',
            'details': {
              'current': {'id': 'n-1', 'rev': 5, 'body': 'Server version'},
            },
          },
        },
        statusCode: 409,
      );

      expect(ex.conflictCurrentRecord, isNotNull);
      expect(ex.conflictCurrentRecord!['rev'], 5);
      expect(ex.fieldErrors, isEmpty);
    });

    test('falls back gracefully when error wrapper is missing', () {
      final ex = AppException.fromJson({'message': 'Bad gateway'}, statusCode: 502);
      expect(ex.code, ErrorCodes.unknown);
      expect(ex.message, 'Bad gateway');
      expect(ex.isRetryable, isTrue);
    });

    test('identifies all force logout error codes', () {
      for (final code in const [
        ErrorCodes.tokenMissing,
        ErrorCodes.tokenInvalid,
        ErrorCodes.sessionRevoked,
        ErrorCodes.refreshTokenInvalid,
        ErrorCodes.refreshTokenReused,
      ]) {
        final ex = AppException(code: code, message: 'err');
        expect(ex.shouldForceLogout, isTrue, reason: code);
      }

      const expired = AppException(
        code: ErrorCodes.tokenExpired,
        message: 'expired',
      );
      expect(expired.shouldForceLogout, isFalse);
    });

    test('classifies offline, network, retryable, and rate-limited messages', () {
      const offline = AppException(code: ErrorCodes.offline, message: '');
      const timeout = AppException(code: ErrorCodes.timeout, message: '');
      const network = AppException(code: ErrorCodes.networkError, message: '');
      const rateWithWait = AppException(
        code: ErrorCodes.rateLimited,
        message: 'wait',
        retryAfterSeconds: 15,
      );
      const rateNoWait = AppException(
        code: ErrorCodes.rateLimited,
        message: 'wait',
      );
      const mediaExpired = AppException(
        code: ErrorCodes.mediaUrlExpired,
        message: 'expired',
      );
      const unconfigured = AppException(
        code: ErrorCodes.featureNotConfigured,
        message: 'off',
      );
      const emptyMsg = AppException(code: ErrorCodes.unknown, message: '');

      expect(offline.isOfflineOrNetwork, isTrue);
      expect(timeout.isOfflineOrNetwork, isTrue);
      expect(network.isOfflineOrNetwork, isTrue);
      expect(offline.isRetryable, isTrue);
      expect(rateWithWait.isRetryable, isTrue);
      expect(rateWithWait.userFriendlyMessage, contains('15 seconds'));
      expect(rateNoWait.userFriendlyMessage, contains('wait a moment'));
      expect(mediaExpired.userFriendlyMessage, contains('expired'));
      expect(unconfigured.userFriendlyMessage, contains('unavailable'));
      expect(emptyMsg.userFriendlyMessage, 'Something went wrong. Please try again.');
      expect(emptyMsg.toString(), contains(ErrorCodes.unknown));
    });
  });

  group('Result', () {
    test('Success exposes data and invokes onSuccess in fold', () {
      const Result<int> result = Success(42);
      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.dataOrNull, 42);
      expect(result.errorOrNull, isNull);
      expect(
        result.fold(onSuccess: (d) => d * 2, onFailure: (_) => -1),
        84,
      );
    });

    test('Failure exposes error and invokes onFailure in fold', () {
      const err = AppException(code: ErrorCodes.offline, message: 'No net');
      const Result<int> result = Failure(err);
      expect(result.isSuccess, isFalse);
      expect(result.isFailure, isTrue);
      expect(result.dataOrNull, isNull);
      expect(result.errorOrNull, err);
      expect(
        result.fold(onSuccess: (d) => '$d', onFailure: (e) => e.code),
        ErrorCodes.offline,
      );
    });
  });
}
