import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/config/app_config.dart';
import 'package:lms_app/core/storage/local_preferences.dart';
import 'package:lms_app/core/storage/secure_token_storage.dart';
import 'package:lms_app/core/utils/debouncer.dart';
import 'package:lms_app/core/utils/formatters.dart';
import 'package:lms_app/core/utils/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppConfig.resolveUrl', () {
    test('preserves absolute http and https URLs', () {
      expect(
        AppConfig.resolveUrl('https://cdn.example.com/v.mp4'),
        'https://cdn.example.com/v.mp4',
      );
      expect(
        AppConfig.resolveUrl('http://localhost:3000/a.pdf'),
        'http://localhost:3000/a.pdf',
      );
    });

    test('resolves root-relative and api-relative paths accurately', () {
      expect(
        AppConfig.resolveUrl('/api/v1/media/1/stream'),
        'https://jobs-task-api.bornocode.com/api/v1/media/1/stream',
      );
      expect(
        AppConfig.resolveUrl('media/1/stream'),
        'https://jobs-task-api.bornocode.com/api/v1/media/1/stream',
      );
    });
  });

  group('Formatters', () {
    test('formats durations across null, zero, negative, minutes, and hours', () {
      expect(Formatters.duration(null), '0:00');
      expect(Formatters.duration(0), '0:00');
      expect(Formatters.duration(-12), '0:00');
      expect(Formatters.duration(65), '1:05');
      expect(Formatters.duration(3665), '1h 01m');
    });

    test('formats playback timestamps accurately', () {
      expect(Formatters.timestamp(null), '');
      expect(Formatters.timestamp(-5), '');
      expect(Formatters.timestamp(0), '00:00');
      expect(Formatters.timestamp(9), '00:09');
      expect(Formatters.timestamp(125), '02:05');
      expect(Formatters.timestamp(3723), '1:02:03');
    });

    test('formats free, BDT, and non-BDT prices', () {
      expect(Formatters.price(0), 'Free');
      expect(Formatters.price(-100), 'Free');
      expect(Formatters.price(1500), '৳1,500');
      expect(Formatters.price(25, currency: 'USD'), 'USD 25');
    });

    test('formats file sizes cleanly across B, KB, MB, GB', () {
      expect(Formatters.fileSize(null), '0 B');
      expect(Formatters.fileSize(0), '0 B');
      expect(Formatters.fileSize(-10), '0 B');
      expect(Formatters.fileSize(512), '512 B');
      expect(Formatters.fileSize(1536), '1.5 KB');
      expect(Formatters.fileSize(25 * 1024), '25 KB');
      expect(Formatters.fileSize(5 * 1024 * 1024), '5.0 MB');
      expect(Formatters.fileSize(2 * 1024 * 1024 * 1024), '2.0 GB');
    });

    test('formats relative times, dates, and level labels', () {
      final now = DateTime.now();
      expect(Formatters.relativeTime(null), '');
      expect(Formatters.relativeTime(now.subtract(const Duration(seconds: 10))), 'Just now');
      expect(Formatters.relativeTime(now.subtract(const Duration(minutes: 5))), '5m ago');
      expect(Formatters.relativeTime(now.subtract(const Duration(hours: 3))), '3h ago');
      expect(Formatters.relativeTime(now.subtract(const Duration(days: 2))), '2d ago');
      expect(Formatters.dateShort(null), '—');
      expect(Formatters.dateTime(null), '—');
      expect(Formatters.levelLabel('beginner'), 'Beginner');
      expect(Formatters.levelLabel('INTERMEDIATE'), 'Intermediate');
      expect(Formatters.levelLabel('advanced'), 'Advanced');
      expect(Formatters.levelLabel('custom'), 'custom');
    });
  });

  group('Validators', () {
    test('validates emails strictly including whitespace and invalid domains', () {
      expect(Validators.email(null), isNotNull);
      expect(Validators.email('   '), isNotNull);
      expect(Validators.email('invalid'), isNotNull);
      expect(Validators.email('a@b'), isNotNull);
      expect(Validators.email(' student@lms.test '), isNull);
    });

    test('validates passwords, required text, and 6-digit reset codes', () {
      expect(Validators.password(null), isNotNull);
      expect(Validators.password('1234567'), isNotNull);
      expect(Validators.password('12345678'), isNull);
      expect(Validators.password('x', minLength: 1), isNull);

      expect(Validators.requiredText('', 'Name'), isNotNull);
      expect(Validators.requiredText('   ', 'Name'), isNotNull);
      expect(Validators.requiredText('a' * 11, 'Name', max: 10), isNotNull);
      expect(Validators.requiredText('Rafiq', 'Name', max: 10), isNull);

      expect(Validators.resetCode('12345'), isNotNull);
      expect(Validators.resetCode('1234567'), isNotNull);
      expect(Validators.resetCode('12a456'), isNotNull);
      expect(Validators.resetCode(' 654321 '), isNull);
    });
  });

  group('Debouncer', () {
    test('coalesces rapid calls and invokes only the latest callback', () async {
      final debouncer = Debouncer(delay: const Duration(milliseconds: 30));
      final calls = <int>[];

      debouncer.run(() => calls.add(1));
      debouncer.run(() => calls.add(2));
      debouncer.run(() => calls.add(3));

      expect(calls, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(calls, [3]);
      debouncer.dispose();
    });

    test('cancel prevents queued callback from executing', () async {
      final debouncer = Debouncer(delay: const Duration(milliseconds: 30));
      var fired = false;
      debouncer.run(() => fired = true);
      debouncer.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(fired, isFalse);
      debouncer.dispose();
    });
  });

  group('StoredTokens', () {
    test('isExpiringSoon handles null, expired, soon, and fresh expiries', () {
      const noExpiry = StoredTokens(
        accessToken: 'a',
        refreshToken: 'r',
        sessionId: 's',
        accessTokenExpiresAt: null,
      );
      final expired = StoredTokens(
        accessToken: 'a',
        refreshToken: 'r',
        sessionId: 's',
        accessTokenExpiresAt: DateTime.now().subtract(const Duration(seconds: 5)),
      );
      final expiringSoon = StoredTokens(
        accessToken: 'a',
        refreshToken: 'r',
        sessionId: 's',
        accessTokenExpiresAt: DateTime.now().add(const Duration(seconds: 20)),
      );
      final fresh = StoredTokens(
        accessToken: 'a',
        refreshToken: 'r',
        sessionId: 's',
        accessTokenExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );

      expect(noExpiry.isExpiringSoon, isFalse);
      expect(expired.isExpiringSoon, isTrue);
      expect(expiringSoon.isExpiringSoon, isTrue);
      expect(fresh.isExpiringSoon, isFalse);
    });
  });

  group('LocalPreferences', () {
    test('persists settings and clears only user session keys on logout', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final prefs = LocalPreferences(sp);

      await prefs.setSyncCursor('cur-1');
      final syncedAt = DateTime.utc(2026, 12, 20, 12, 0);
      await prefs.setLastSyncedAt(syncedAt);
      await prefs.setCachedUserJson('{"id":"1"}');
      await prefs.setLastOpenedLesson(courseId: 'c-1', lessonId: 'l-2');
      await prefs.setThemeMode('dark');
      await prefs.setWifiOnlyDownloads(true);

      expect(prefs.syncCursor, 'cur-1');
      expect(prefs.lastSyncedAt, syncedAt);
      expect(prefs.cachedUserJson, '{"id":"1"}');
      expect(prefs.lastCourseId, 'c-1');
      expect(prefs.lastLessonId, 'l-2');
      expect(prefs.themeMode, 'dark');
      expect(prefs.wifiOnlyDownloads, isTrue);

      await prefs.clearUserSessionData();

      expect(prefs.syncCursor, isNull);
      expect(prefs.lastSyncedAt, isNull);
      expect(prefs.cachedUserJson, isNull);
      expect(prefs.lastCourseId, isNull);
      expect(prefs.lastLessonId, isNull);
      expect(prefs.themeMode, 'dark');
      expect(prefs.wifiOnlyDownloads, isTrue);
    });
  });
}
