import 'dart:async';

import 'package:lms_app/core/network/connectivity_service.dart';
import 'package:lms_app/core/storage/secure_token_storage.dart';
import 'package:lms_app/core/sync/sync_models.dart';
import 'package:lms_app/features/auth/data/session_model.dart';
import 'package:lms_app/features/auth/data/user_model.dart';
import 'package:lms_app/features/courses/data/course_models.dart';
import 'package:lms_app/features/notes/data/note_model.dart';
import 'package:mocktail/mocktail.dart';
import 'package:lms_app/features/auth/domain/auth_repository.dart';
import 'package:lms_app/features/courses/domain/course_repository.dart';
import 'package:lms_app/features/notes/domain/note_repository.dart';
import 'package:lms_app/features/assessments/data/assessment_remote_data_source.dart';
import 'package:lms_app/core/sync/sync_engine.dart';

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({bool initialOnline = true, bool initialWifi = true})
    : _online = initialOnline,
      _wifi = initialWifi;

  bool _online;
  bool _wifi;
  final _ctrl = StreamController<bool>.broadcast();

  @override
  bool get isOnline => _online;

  @override
  bool get isWifi => _wifi;

  @override
  Stream<bool> get onlineStream => _ctrl.stream;

  @override
  Future<bool> checkNow() async => _online;

  void setOnline(bool value, {bool? wifi}) {
    _online = value;
    if (wifi != null) _wifi = wifi;
    if (!_ctrl.isClosed) {
      _ctrl.add(value);
    }
  }

  @override
  void dispose() {
    if (!_ctrl.isClosed) {
      _ctrl.close();
    }
  }
}

class InMemoryTokenStorage extends SecureTokenStorage {
  StoredTokens? stored;
  int saveCalls = 0;
  int clearCalls = 0;

  @override
  Future<StoredTokens?> read() async => stored;

  @override
  Future<void> save(StoredTokens tokens) async {
    saveCalls++;
    stored = tokens;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    stored = null;
  }
}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockCourseRepository extends Mock implements CourseRepository {}

class MockNoteRepository extends Mock implements NoteRepository {}

class MockAssessmentRemoteDataSource extends Mock
    implements AssessmentRemoteDataSource {}

class MockSyncEngine extends Mock implements SyncEngine {}

UserModel sampleUser({String id = 'u-1', String name = 'Rafiq Ahmed'}) {
  final now = DateTime.utc(2026, 12, 1);
  return UserModel(
    id: id,
    name: name,
    email: 'rafiq@lms.test',
    role: 'student',
    isActive: true,
    createdAt: now,
    updatedAt: now,
  );
}

CourseModel sampleCourse({
  String id = 'c-1',
  String title = 'Flutter Mastery',
  String category = 'Mobile',
  String level = 'intermediate',
  int price = 0,
  bool isEnrolled = false,
  bool isBookmarked = false,
  int lessonCount = 4,
  int studentCount = 120,
  double? ratingAverage = 4.7,
  int ratingCount = 24,
  DateTime? createdAt,
}) {
  final ts = createdAt ?? DateTime.utc(2026, 11, 1);
  return CourseModel(
    id: id,
    title: title,
    description: 'Build production offline-first mobile apps.',
    category: category,
    level: level,
    status: 'published',
    thumbnailUrl: null,
    instructorId: 'inst-1',
    instructorName: 'Tariq Mahmud',
    lessonCount: lessonCount,
    studentCount: studentCount,
    isEnrolled: isEnrolled,
    isBookmarked: isBookmarked,
    price: price,
    ratingAverage: ratingAverage,
    ratingCount: ratingCount,
    rev: 1,
    createdAt: ts,
    updatedAt: ts,
  );
}

LessonModel sampleLesson({
  String id = 'l-1',
  String courseId = 'c-1',
  String title = 'Introduction',
  String type = 'video',
  int position = 0,
  int? durationSeconds = 300,
  bool isPreview = false,
  bool isLocked = false,
}) {
  final ts = DateTime.utc(2026, 11, 2);
  return LessonModel(
    id: id,
    courseId: courseId,
    title: title,
    type: type,
    content: type == 'article' ? 'Article body content' : null,
    mediaId: type == 'article' ? null : 'm-$id',
    durationSeconds: durationSeconds,
    position: position,
    isPreview: isPreview,
    isLocked: isLocked,
    rev: 1,
    createdAt: ts,
    updatedAt: ts,
  );
}

NoteModel sampleNote({
  String id = 'n-1',
  String lessonId = 'l-1',
  String body = 'Key formula for state management',
  int? atSeconds = 75,
  int rev = 1,
  bool isDirty = false,
  String? lessonTitle = 'Introduction',
  String? courseTitle = 'Flutter Mastery',
  String? courseId = 'c-1',
}) {
  final ts = DateTime.utc(2026, 12, 10);
  return NoteModel(
    id: id,
    lessonId: lessonId,
    body: body,
    atSeconds: atSeconds,
    rev: rev,
    isDirty: isDirty,
    createdAt: ts,
    updatedAt: ts,
    lessonTitle: lessonTitle,
    courseTitle: courseTitle,
    courseId: courseId,
  );
}

SessionModel sampleSession({
  String id = 's-1',
  bool isCurrent = true,
  String? deviceName = 'Pixel 9',
}) {
  final ts = DateTime.utc(2026, 12, 10);
  return SessionModel(
    id: id,
    deviceName: deviceName,
    createdAt: ts,
    lastUsedAt: ts,
    expiresAt: ts.add(const Duration(days: 30)),
    isCurrent: isCurrent,
  );
}

SyncSnapshot sampleSync({
  SyncPhase phase = SyncPhase.idle,
  int pendingCount = 0,
  int conflictCount = 0,
  bool isOnline = true,
  DateTime? lastSyncedAt,
  String? lastError,
}) {
  return SyncSnapshot(
    phase: phase,
    pendingCount: pendingCount,
    conflictCount: conflictCount,
    isOnline: isOnline,
    lastSyncedAt: lastSyncedAt,
    lastError: lastError,
  );
}
