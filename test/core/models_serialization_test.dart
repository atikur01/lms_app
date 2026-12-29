import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/network/api_response.dart';
import 'package:lms_app/core/network/ws_client.dart';
import 'package:lms_app/features/assessments/data/assessment_models.dart';
import 'package:lms_app/features/auth/data/session_model.dart';
import 'package:lms_app/features/auth/data/user_model.dart';
import 'package:lms_app/features/certificates/data/certificate_repository.dart';
import 'package:lms_app/features/chat/data/message_model.dart';
import 'package:lms_app/features/courses/data/course_models.dart';
import 'package:lms_app/features/notifications/data/notification_model.dart';
import 'package:lms_app/features/payments/data/payment_repository.dart';
import 'package:lms_app/features/player/data/playback_models.dart';

void main() {
  group('UserModel & SessionModel', () {
    test('round-trips JSON and handles single, multi, and blank names for initials', () {
      final user = UserModel.fromJson({
        'id': 'u-1',
        'name': 'Rafiq Ahmed Khan',
        'email': 'rafiq@lms.test',
        'role': 'student',
        'isActive': true,
        'createdAt': '2026-12-01T00:00:00.000Z',
        'updatedAt': '2026-12-02T00:00:00.000Z',
      });
      expect(user.initials, 'RK');
      expect(UserModel.fromJson(user.toJson()).email, 'rafiq@lms.test');

      final single = UserModel.fromJson({
        'id': 'u-2',
        'name': 'Nadia',
        'email': 'n@lms.test',
      });
      expect(single.initials, 'N');

      final empty = UserModel.fromJson({'id': 'u-3', 'name': '   '});
      expect(empty.initials, 'U');
    });

    test('parses SessionModel accurately', () {
      final session = SessionModel.fromJson({
        'id': 's-1',
        'deviceName': null,
        'createdAt': '2026-12-01T10:00:00.000Z',
        'lastUsedAt': '2026-12-05T10:00:00.000Z',
        'expiresAt': '2027-01-01T10:00:00.000Z',
        'isCurrent': true,
      });
      expect(session.deviceName, isNull);
      expect(session.isCurrent, isTrue);
    });
  });

  group('CourseFilter', () {
    test('equality, copyWith, clear flags, and hasActiveFilters behave correctly', () {
      const base = CourseFilter();
      expect(base.hasActiveFilters, isFalse);

      final filtered = base.copyWith(category: 'Mobile', level: 'advanced', sort: 'newest');
      expect(filtered.hasActiveFilters, isTrue);
      expect(filtered, const CourseFilter(category: 'Mobile', level: 'advanced', sort: 'newest'));

      final cleared = filtered.copyWith(clearCategory: true, clearLevel: true, sort: 'popular');
      expect(cleared, base);
      expect(cleared.hasActiveFilters, isFalse);
    });
  });

  group('PlaybackModel', () {
    test('prefers HLS stream URL when present and detects expiring URLs', () {
      final withHls = PlaybackModel.fromJson({
        'lessonId': 'l-1',
        'kind': 'video',
        'mimeType': 'video/mp4',
        'sizeBytes': 1024,
        'durationSeconds': 300,
        'url': '/media/1/stream',
        'hlsUrl': '/media/1/hls/master.m3u8',
        'urlExpiresAt': DateTime.now().add(const Duration(seconds: 30)).toIso8601String(),
        'resumeAtSeconds': 44,
      });
      expect(withHls.preferredStreamUrl, '/media/1/hls/master.m3u8');
      expect(withHls.isExpiringSoon, isTrue);
      expect(withHls.resumeAtSeconds, 44);

      final directOnly = PlaybackModel.fromJson({
        'lessonId': 'l-2',
        'kind': 'audio',
        'mimeType': 'audio/mpeg',
        'sizeBytes': 512,
        'durationSeconds': 100,
        'url': '/media/2/stream',
        'hlsUrl': '',
        'urlExpiresAt': DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
        'resumeAtSeconds': 0,
      });
      expect(directOnly.preferredStreamUrl, '/media/2/stream');
      expect(directOnly.isExpiringSoon, isFalse);
    });
  });

  group('Assessment models', () {
    test('parses QuizModel and checks attempt limits', () {
      final unlimited = QuizModel.fromJson({
        'id': 'q-1',
        'courseId': 'c-1',
        'title': 'Unit 1',
        'description': 'Basics',
        'timeLimitSeconds': 600,
        'passPercent': 70,
        'maxAttempts': null,
        'questionCount': 5,
        'totalPoints': 10,
        'attemptsUsed': 99,
        'bestPercent': 80,
        'passed': true,
      });
      expect(unlimited.hasAttemptsLeft, isTrue);

      final exhausted = QuizModel.fromJson({
        'id': 'q-2',
        'maxAttempts': 2,
        'attemptsUsed': 2,
      });
      expect(exhausted.hasAttemptsLeft, isFalse);
    });

    test('parses QuizAttemptModel with questions and saved answer map', () {
      final attempt = QuizAttemptModel.fromJson({
        'id': 'a-1',
        'quizId': 'q-1',
        'status': 'submitted',
        'startedAt': '2026-12-01T10:00:00Z',
        'expiresAt': null,
        'submittedAt': '2026-12-01T10:05:00Z',
        'serverTime': '2026-12-01T10:05:00Z',
        'score': 8,
        'totalPoints': 10,
        'percent': 80,
        'passed': true,
        'answers': [
          {'questionId': 'qq-1', 'selected': [1, 2]},
        ],
        'questions': [
          {
            'id': 'qq-1',
            'text': 'Which are Dart types?',
            'options': ['var', 'int', 'String'],
            'points': 5,
            'isMultiple': true,
            'correct': [1, 2],
            'explanation': 'int and String are concrete types.',
          },
        ],
      });
      expect(attempt.isSubmitted, isTrue);
      expect(attempt.answers['qq-1'], [1, 2]);
      expect(attempt.questions.first.isMultiple, isTrue);
      expect(attempt.questions.first.correct, [1, 2]);
    });

    test('parses AssignmentModel with overdue status and graded submission', () {
      final past = AssignmentModel.fromJson({
        'id': 'as-1',
        'courseId': 'c-1',
        'title': 'Essay',
        'instructions': 'Write 500 words',
        'maxScore': 50,
        'dueAt': '2020-01-01T00:00:00Z',
        'mySubmission': {
          'id': 'sub-1',
          'assignmentId': 'as-1',
          'userId': 'u-1',
          'userName': 'Rafiq',
          'text': 'My essay',
          'fileName': 'essay.pdf',
          'fileSizeBytes': 2048,
          'fileUrl': '/files/essay.pdf',
          'submittedAt': '2020-01-02T00:00:00Z',
          'isLate': true,
          'status': 'graded',
          'score': 45,
          'feedback': 'Well structured',
          'gradedAt': '2020-01-03T00:00:00Z',
        },
      });
      expect(past.isPastDue, isTrue);
      expect(past.mySubmission!.isGraded, isTrue);
      expect(past.mySubmission!.isLate, isTrue);
      expect(past.mySubmission!.score, 45);
    });
  });

  group('Chat, Notification, Order, Certificate, Pagination & WS models', () {
    test('round-trips ChatMessageModel and NotificationModel DB mappings', () {
      final msg = ChatMessageModel.fromJson({
        'id': 'm-1',
        'seq': 12,
        'clientId': 'cl-1',
        'courseId': 'c-1',
        'userId': 'u-1',
        'userName': 'Rafiq',
        'body': 'Hello class!',
        'createdAt': '2026-12-10T10:00:00Z',
      });
      final restoredMsg = ChatMessageModel.fromDb(msg.toDb());
      expect(restoredMsg.seq, 12);
      expect(restoredMsg.body, 'Hello class!');

      final notif = NotificationModel.fromJson({
        'id': 'nt-1',
        'type': 'grade',
        'title': 'Assignment graded',
        'body': 'You scored 45/50',
        'data': {'assignmentId': 'as-1'},
        'readAt': null,
        'createdAt': '2026-12-10T10:00:00Z',
      });
      expect(notif.isRead, isFalse);
      final restoredNotif = NotificationModel.fromDb(notif.toDb());
      expect(restoredNotif.data['assignmentId'], 'as-1');
      expect(notif.copyWith(readAt: DateTime.utc(2026, 12, 11)).isRead, isTrue);
    });

    test('parses OrderModel, CheckoutPayload, CertificateModel, metas, and WsEvent', () {
      final checkout = CheckoutPayload.fromJson({
        'order': {
          'id': 'o-1',
          'courseId': 'c-1',
          'courseTitle': 'Flutter',
          'amount': 1200,
          'currency': 'BDT',
          'provider': 'sslcommerz',
          'status': 'paid',
          'paidAt': '2026-12-10T12:00:00Z',
          'createdAt': '2026-12-10T11:55:00Z',
        },
        'paymentUrl': 'https://pay.test/checkout',
      });
      expect(checkout.order.isPaid, isTrue);
      expect(checkout.paymentUrl, 'https://pay.test/checkout');

      final cert = CertificateModel.fromJson({
        'id': 'cert-1',
        'serial': 'LF-2026-001',
        'courseId': 'c-1',
        'studentName': 'Rafiq',
        'courseTitle': 'Flutter',
        'instructorName': 'Tariq',
        'issuedAt': '2026-12-10T12:00:00Z',
        'pdfUrl': '/certificates/cert-1/pdf',
        'verifyUrl': '/certificates/verify/LF-2026-001',
      });
      expect(cert.serial, 'LF-2026-001');

      final pageMeta = PageMeta.fromJson({
        'page': 2,
        'limit': 20,
        'total': 55,
        'totalPages': 3,
        'hasNext': true,
        'hasPrev': true,
      });
      expect(pageMeta.totalPages, 3);
      expect(pageMeta.hasNext, isTrue);

      final cursorMeta = CursorMeta.fromJson({'nextCursor': 99, 'hasMore': true});
      expect(cursorMeta.nextCursor, 99);
      expect(cursorMeta.hasMore, isTrue);

      final event = WsEvent.fromJson({
        'type': 'sync.changed',
        'data': {'entity': 'note'},
        'requestId': 'r-1',
      });
      expect(event.type, 'sync.changed');
      expect(event.data?['entity'], 'note');
      expect(event.requestId, 'r-1');
    });
  });
}
