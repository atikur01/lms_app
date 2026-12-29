import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/config/app_config.dart';
import 'package:lms_app/core/database/app_database.dart';
import 'package:lms_app/core/network/api_client.dart';
import 'package:lms_app/core/network/token_refresh_manager.dart';
import 'package:lms_app/core/storage/local_preferences.dart';
import 'package:lms_app/core/sync/sync_engine.dart';
import 'package:lms_app/features/chat/data/chat_repository.dart';
import 'package:lms_app/features/courses/data/course_local_data_source.dart';
import 'package:lms_app/features/courses/data/course_models.dart';
import 'package:lms_app/features/courses/data/course_remote_data_source.dart';
import 'package:lms_app/features/courses/data/course_repository_impl.dart';
import 'package:lms_app/features/notes/data/note_local_data_source.dart';
import 'package:lms_app/features/notes/data/note_repository_impl.dart';
import 'package:lms_app/features/notifications/data/notification_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fake_http_adapter.dart';
import '../helpers/test_doubles.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late AppDatabase db;
  late FakeConnectivityService connectivity;
  late SyncEngine syncEngine;
  late ApiClient apiClient;
  late FakeHttpClientAdapter adapter;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = LocalPreferences(await SharedPreferences.getInstance());
    db = AppDatabase.forPath(inMemoryDatabasePath);
    await db.database;
    connectivity = FakeConnectivityService(initialOnline: false);
    adapter = FakeHttpClientAdapter((options, bodyBytes) async {
      if (options.path == '/courses') {
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': [
            {
              'id': 'c-net',
              'title': 'Synced Course',
              'description': 'Desc',
              'category': 'Backend',
              'level': 'beginner',
              'status': 'published',
              'thumbnailUrl': null,
              'instructorId': 'i-1',
              'instructorName': 'Instructor',
              'lessonCount': 3,
              'studentCount': 10,
              'isEnrolled': false,
              'isBookmarked': false,
              'price': 0,
              'ratingAverage': 4.5,
              'ratingCount': 2,
              'rev': 1,
              'createdAt': '2026-12-01T00:00:00Z',
              'updatedAt': '2026-12-01T00:00:00Z',
            },
          ],
          'meta': {
            'page': 1,
            'limit': 50,
            'total': 1,
            'totalPages': 1,
            'hasNext': false,
            'hasPrev': false,
          },
        });
      }
      if (options.path.endsWith('/messages') && options.method == 'POST') {
        final req = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {
            'id': 'm-1',
            'seq': 7,
            'clientId': req['clientId'],
            'courseId': 'c-1',
            'userId': 'u-1',
            'userName': 'Rafiq',
            'body': req['body'],
            'createdAt': '2026-12-10T10:00:00Z',
          },
        });
      }
      if (options.path == '/notifications') {
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': [
            {
              'id': 'nt-1',
              'type': 'info',
              'title': 'Welcome',
              'body': 'Start learning',
              'data': {},
              'readAt': null,
              'createdAt': '2026-12-10T10:00:00Z',
            },
          ],
          'meta': {
            'page': 1,
            'limit': 50,
            'total': 1,
            'totalPages': 1,
            'hasNext': false,
            'hasPrev': false,
          },
        });
      }
      return FakeHttpClientAdapter.jsonResponse({'success': true, 'data': null});
    });

    final tokenStorage = InMemoryTokenStorage();
    final refreshManager = TokenRefreshManager(
      tokenStorage: tokenStorage,
      onSessionInvalidated: () {},
      refreshDio: Dio(BaseOptions(baseUrl: AppConfig.baseUrl))
        ..httpClientAdapter = adapter,
    );
    apiClient = ApiClient(
      tokenStorage: tokenStorage,
      refreshManager: refreshManager,
      connectivityService: connectivity,
    )..rawDio.httpClientAdapter = adapter;
    syncEngine = SyncEngine(
      db: db,
      apiClient: apiClient,
      connectivityService: connectivity,
      prefs: prefs,
    );
  });

  tearDown(() async {
    syncEngine.dispose();
    connectivity.dispose();
    await db.close();
  });

  test('CourseRepositoryImpl writes bookmarks, enrollments, and progress locally and queues mutations', () async {
    final local = CourseLocalDataSource(db);
    await local.upsertCourses([sampleCourse(id: 'c-1')]);
    final repo = CourseRepositoryImpl(
      local: local,
      remote: CourseRemoteDataSource(apiClient),
      syncEngine: syncEngine,
      connectivity: connectivity,
    );

    await repo.toggleBookmark('c-1', true);
    await repo.enrollFreeCourse('c-1');
    await repo.saveProgress(lessonId: 'l-1', positionSeconds: 60, completed: true, triggerSync: false);

    final course = await repo.getCourseDetail('c-1');
    expect(course?.isBookmarked, isTrue);
    expect(course?.isEnrolled, isTrue);
    expect((await repo.getLessonProgress('l-1'))?.isCompleted, isTrue);
    expect(await syncEngine.getPendingCount(), 3);

    connectivity.setOnline(true);
    final refreshed = await repo.getCourses(const CourseFilter(), forceRefresh: true);
    expect(refreshed.any((c) => c.id == 'c-net'), isTrue);
  });

  test('NoteRepositoryImpl creates, updates with baseRev when synced, and deletes offline', () async {
    final local = NoteLocalDataSource(db);
    final repo = NoteRepositoryImpl(local: local, syncEngine: syncEngine);

    final created = await repo.createNote(
      lessonId: 'l-1',
      body: 'Initial note',
      atSeconds: 30,
    );
    expect(created.isDirty, isTrue);

    final syncedNote = sampleNote(id: created.id, lessonId: 'l-1', body: 'Initial note', rev: 2);
    await repo.updateNote(existing: syncedNote, body: 'Edited note', atSeconds: 45);

    final queueBeforeDelete = await syncEngine.getQueuedMutations();
    final editMutation = queueBeforeDelete.firstWhere((m) => m.baseRev == 2);
    expect(editMutation.payload['body'], 'Edited note');

    await repo.deleteNote(syncedNote);
    expect(await local.getNote(created.id), isNull);
    final queueAfterDelete = await syncEngine.getQueuedMutations();
    expect(queueAfterDelete.any((m) => m.type == 'note.delete' && m.baseRev == 2), isTrue);
  });

  test('ChatRepository and NotificationRepository persist messages and read states locally', () async {
    connectivity.setOnline(true);
    final chatRepo = ChatRepository(apiClient, db);
    final msg = await chatRepo.sendMessage(
      courseId: 'c-1',
      body: 'Hi team',
      clientId: 'cl-1',
    );
    expect(msg.seq, 7);
    expect((await chatRepo.getCachedMessages('c-1')).length, 1);
    await chatRepo.deleteCachedMessage('m-1');
    expect(await chatRepo.getCachedMessages('c-1'), isEmpty);

    final notifRepo = NotificationRepository(apiClient, db);
    final fetched = await notifRepo.fetchAndCache();
    expect(fetched.first.isRead, isFalse);
    await notifRepo.markRead('nt-1');
    final cached = await notifRepo.getCached();
    expect(cached.first.isRead, isTrue);
  });
}
