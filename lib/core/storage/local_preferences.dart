import 'package:shared_preferences/shared_preferences.dart';

class LocalPreferences {
  LocalPreferences(this._prefs);

  static const _syncCursorKey = 'sync.cursor';
  static const _lastSyncedAtKey = 'sync.lastSyncedAt';
  static const _cachedUserKey = 'auth.cachedUser';
  static const _themeModeKey = 'ui.themeMode';
  static const _wifiOnlyDownloadsKey = 'downloads.wifiOnly';
  static const _lastLessonIdKey = 'learning.lastLessonId';
  static const _lastCourseIdKey = 'learning.lastCourseId';

  final SharedPreferences _prefs;

  String? get syncCursor {
    final value = _prefs.getString(_syncCursorKey);
    return (value == null || value.isEmpty) ? null : value;
  }

  Future<void> setSyncCursor(String? cursor) async {
    if (cursor == null || cursor.isEmpty) {
      await _prefs.remove(_syncCursorKey);
    } else {
      await _prefs.setString(_syncCursorKey, cursor);
    }
  }

  DateTime? get lastSyncedAt {
    final raw = _prefs.getString(_lastSyncedAtKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setLastSyncedAt(DateTime time) async {
    await _prefs.setString(_lastSyncedAtKey, time.toIso8601String());
  }

  String? get cachedUserJson => _prefs.getString(_cachedUserKey);

  Future<void> setCachedUserJson(String? json) async {
    if (json == null || json.isEmpty) {
      await _prefs.remove(_cachedUserKey);
    } else {
      await _prefs.setString(_cachedUserKey, json);
    }
  }

  String get themeMode => _prefs.getString(_themeModeKey) ?? 'system';

  Future<void> setThemeMode(String mode) async {
    await _prefs.setString(_themeModeKey, mode);
  }

  bool get wifiOnlyDownloads => _prefs.getBool(_wifiOnlyDownloadsKey) ?? false;

  Future<void> setWifiOnlyDownloads(bool value) async {
    await _prefs.setBool(_wifiOnlyDownloadsKey, value);
  }

  String? get lastLessonId => _prefs.getString(_lastLessonIdKey);
  String? get lastCourseId => _prefs.getString(_lastCourseIdKey);

  Future<void> setLastOpenedLesson({
    required String courseId,
    required String lessonId,
  }) async {
    await Future.wait([
      _prefs.setString(_lastCourseIdKey, courseId),
      _prefs.setString(_lastLessonIdKey, lessonId),
    ]);
  }

  Future<void> clearUserSessionData() async {
    await Future.wait([
      _prefs.remove(_syncCursorKey),
      _prefs.remove(_lastSyncedAtKey),
      _prefs.remove(_cachedUserKey),
      _prefs.remove(_lastLessonIdKey),
      _prefs.remove(_lastCourseIdKey),
    ]);
  }
}
