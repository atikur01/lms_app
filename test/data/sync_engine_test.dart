import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/config/app_config.dart';
import 'package:lms_app/core/database/app_database.dart';
import 'package:lms_app/core/errors/error_codes.dart';
import 'package:lms_app/core/network/api_client.dart';
import 'package:lms_app/core/network/token_refresh_manager.dart';
import 'package:lms_app/core/storage/local_preferences.dart';
import 'package:lms_app/core/sync/sync_engine.dart';
import 'package:lms_app/core/sync/sync_models.dart';
import 'package:lms_app/features/courses/data/course_local_data_source.dart';
import 'package:lms_app/features/notes/data/note_local_data_source.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fake_http_adapter.dart';
import '../helpers/test_doubles.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late AppDatabase db;
  late FakeConnectivityService connectivity;
  late InMemoryTokenStorage tokenStorage;
  late LocalPreferences prefs;
  late CourseLocalDataSource courseLocal;
  late NoteLocalDataSource noteLocal;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = LocalPreferences(await SharedPreferences.getInstance());
    db = AppDatabase.forPath(inMemoryDatabasePath);
    await db.database;
    connectivity = FakeConnectivityService(initialOnline: true);
    tokenStorage = InMemoryTokenStorage();
    courseLocal = CourseLocalDataSource(db);
    noteLocal = NoteLocalDataSource(db);
  });

  tearDown(() async {
    connectivity.dispose();
    await db.close();
  });

  SyncEngine buildEngine(FakeHttpClientAdapter adapter) {
    final refreshDio = Dio(BaseOptions(baseUrl: AppConfig.baseUrl))
      ..httpClientAdapter = adapter;
    final refreshManager = TokenRefreshManager(
      tokenStorage: tokenStorage,
      onSessionInvalidated: () {},
      refreshDio: refreshDio,
    );
    final apiClient = ApiClient(
      tokenStorage: tokenStorage,
      refreshManager: refreshManager,
      connectivityService: connectivity,
    )..rawDio.httpClientAdapter = adapter;
    return SyncEngine(
      db: db,
      apiClient: apiClient,
      connectivityService: connectivity,
      prefs: prefs,
    );
  }

  group('SyncEngine (outbox, conflicts, rollback, cursor safety)', () {
    test('queues mutation offline without calling API and pushes automatically on reconnect', () async {
      connectivity.setOnline(false);
      var pushedCount = 0;

      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        if (options.path == '/sync/push') {
          final body = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
          final mutations = body['mutations'] as List;
          pushedCount = mutations.length;
          return FakeHttpClientAdapter.jsonResponse({
            'success': true,
            'data': {
              'results': mutations.map((m) {
                final map = m as Map<String, dynamic>;
                return {
                  'mutationId': map['mutationId'],
                  'status': 'applied',
                  'duplicate': false,
                  'record': {
                    'id': (map['data'] as Map)['id'],
                    'lessonId': (map['data'] as Map)['lessonId'],
                    'body': (map['data'] as Map)['body'],
                    'atSeconds': (map['data'] as Map)['atSeconds'],
                    'rev': 1,
                    'createdAt': '2026-12-10T00:00:00Z',
                    'updatedAt': '2026-12-10T00:00:00Z',
                  },
                  'error': null,
                };
              }).toList(),
            },
          });
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'c-1', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      await engine.initialize();
      await engine.enqueueMutation(
        type: 'note.upsert',
        entityId: 'n-1',
        payload: {'id': 'n-1', 'lessonId': 'l-1', 'body': 'Offline note', 'atSeconds': 10},
      );

      expect(adapter.requests, isEmpty);
      expect(await engine.getPendingCount(), 1);
      expect(engine.state.phase, SyncPhase.offline);

      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(pushedCount, 1);
      expect(await engine.getPendingCount(), 0);
      final saved = await noteLocal.getNote('n-1');
      expect(saved?.isDirty, isFalse);
      expect(saved?.rev, 1);
      expect(await db.getMeta('sync.cursor'), 'c-1');
      engine.dispose();
    });

    test('splits more than 50 queued mutations into ordered batches', () async {
      connectivity.setOnline(false);
      final batchSizes = <int>[];
      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        if (options.path == '/sync/push') {
          final body = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
          final mutations = body['mutations'] as List;
          batchSizes.add(mutations.length);
          return FakeHttpClientAdapter.jsonResponse({
            'success': true,
            'data': {
              'results': mutations.map((m) {
                final map = m as Map<String, dynamic>;
                return {
                  'mutationId': map['mutationId'],
                  'status': 'applied',
                  'duplicate': false,
                  'record': null,
                  'error': null,
                };
              }).toList(),
            },
          });
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'cur-batch', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      for (var i = 0; i < 65; i++) {
        await engine.enqueueMutation(
          type: 'bookmark.upsert',
          entityId: 'c-$i',
          payload: {'courseId': 'c-$i'},
          triggerSync: false,
        );
      }

      connectivity.setOnline(true);
      await engine.syncNow();

      expect(batchSizes, [50, 15]);
      expect(await engine.getPendingCount(), 0);
      engine.dispose();
    });

    test('records note conflict and resolves via Keep Local or Keep Server', () async {
      connectivity.setOnline(false);
      var pushAttempt = 0;
      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        if (options.path == '/sync/push') {
          pushAttempt++;
          final body = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
          final mutation = (body['mutations'] as List).first as Map<String, dynamic>;
          if (pushAttempt == 1) {
            return FakeHttpClientAdapter.jsonResponse({
              'success': true,
              'data': {
                'results': [
                  {
                    'mutationId': mutation['mutationId'],
                    'status': 'conflict',
                    'duplicate': false,
                    'record': {
                      'id': 'n-1',
                      'lessonId': 'l-1',
                      'body': 'Server version',
                      'atSeconds': 20,
                      'rev': 3,
                      'createdAt': '2026-12-01T00:00:00Z',
                      'updatedAt': '2026-12-02T00:00:00Z',
                    },
                    'error': {'code': ErrorCodes.revisionConflict, 'message': 'Newer version exists'},
                  },
                ],
              },
            });
          }
          expect(mutation['baseRev'], 3);
          return FakeHttpClientAdapter.jsonResponse({
            'success': true,
            'data': {
              'results': [
                {
                  'mutationId': mutation['mutationId'],
                  'status': 'applied',
                  'duplicate': false,
                  'record': {
                    'id': 'n-1',
                    'lessonId': 'l-1',
                    'body': 'My offline edit',
                    'atSeconds': 20,
                    'rev': 4,
                    'createdAt': '2026-12-01T00:00:00Z',
                    'updatedAt': '2026-12-03T00:00:00Z',
                  },
                  'error': null,
                },
              ],
            },
          });
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'c-2', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      await engine.enqueueMutation(
        type: 'note.upsert',
        entityId: 'n-1',
        baseRev: 1,
        payload: {'id': 'n-1', 'lessonId': 'l-1', 'body': 'My offline edit', 'atSeconds': 20},
        triggerSync: false,
      );

      connectivity.setOnline(true);
      await engine.syncNow();

      final conflicts = await engine.getConflicts();
      expect(conflicts.length, 1);
      expect((await noteLocal.getNote('n-1'))?.body, 'Server version');

      await engine.resolveConflictKeepLocal(conflicts.first);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(await engine.getConflicts(), isEmpty);
      final resolved = await noteLocal.getNote('n-1');
      expect(resolved?.body, 'My offline edit');
      expect(resolved?.rev, 4);
      engine.dispose();
    });

    test('rolls back rejected optimistic enrollment, bookmark, and new note mutations', () async {
      await courseLocal.upsertCourses([sampleCourse(id: 'c-paid', price: 1500)]);
      await courseLocal.setEnrollmentLocal('c-paid', true);
      await courseLocal.setBookmarkLocal('c-paid', true);
      await noteLocal.upsertLocal(id: 'n-bad', lessonId: 'l-1', body: 'Bad', rev: 0);

      final rejectedMessages = <String>[];
      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        if (options.path == '/sync/push') {
          final body = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
          final mutations = body['mutations'] as List;
          return FakeHttpClientAdapter.jsonResponse({
            'success': true,
            'data': {
              'results': mutations.map((m) {
                final map = m as Map<String, dynamic>;
                return {
                  'mutationId': map['mutationId'],
                  'status': 'rejected',
                  'duplicate': false,
                  'record': null,
                  'error': {'code': ErrorCodes.paymentRequired, 'message': 'Rejected ${map['type']}'},
                };
              }).toList(),
            },
          });
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'c-rej', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      engine.rejectedMessageStream.listen(rejectedMessages.add);

      await engine.enqueueMutation(
        type: 'enrollment.upsert',
        entityId: 'c-paid',
        payload: {'courseId': 'c-paid'},
        triggerSync: false,
      );
      await engine.enqueueMutation(
        type: 'bookmark.upsert',
        entityId: 'c-paid',
        payload: {'courseId': 'c-paid'},
        triggerSync: false,
      );
      await engine.enqueueMutation(
        type: 'note.upsert',
        entityId: 'n-bad',
        payload: {'id': 'n-bad', 'lessonId': 'l-1', 'body': 'Bad'},
        triggerSync: false,
      );

      await engine.syncNow();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final course = await courseLocal.getCourse('c-paid');
      expect(course!.isEnrolled, isFalse);
      expect(course.isBookmarked, isFalse);
      expect(await noteLocal.getNote('n-bad'), isNull);
      expect(rejectedMessages.length, 3);
      engine.dispose();
    });

    test('protects pending local notes and progress from being overwritten during pull', () async {
      await noteLocal.upsertLocal(id: 'n-pending', lessonId: 'l-1', body: 'Unsynced draft', rev: 1);
      await courseLocal.upsertProgressLocal(lessonId: 'l-1', positionSeconds: 150, completed: false);

      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        if (options.path == '/sync/push') {
          final body = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
          final mutations = body['mutations'] as List;
          return FakeHttpClientAdapter.jsonResponse({
            'success': true,
            'data': {
              'results': mutations.map((m) {
                final map = m as Map<String, dynamic>;
                return {
                  'mutationId': map['mutationId'],
                  'status': 'retry_later',
                  'duplicate': false,
                  'record': null,
                  'error': {'code': ErrorCodes.internalError, 'message': 'Temporary'},
                };
              }).toList(),
            },
          });
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {
            'changes': [
              {
                'entity': 'note',
                'id': 'n-pending',
                'op': 'upsert',
                'record': {
                  'id': 'n-pending',
                  'lessonId': 'l-1',
                  'body': 'Stale server copy',
                  'atSeconds': 0,
                  'rev': 1,
                  'createdAt': '2026-12-01T00:00:00Z',
                  'updatedAt': '2026-12-01T00:00:00Z',
                },
              },
              {
                'entity': 'progress',
                'id': 'p-1',
                'op': 'upsert',
                'record': {
                  'id': 'p-1',
                  'lessonId': 'l-1',
                  'positionSeconds': 5,
                  'status': 'in_progress',
                  'rev': 1,
                  'clientUpdatedAt': '2026-12-01T00:00:00Z',
                  'updatedAt': '2026-12-01T00:00:00Z',
                },
              },
            ],
            'cursor': 'cur-protect',
            'hasMore': false,
          },
        });
      });

      final engine = buildEngine(adapter);
      await engine.enqueueMutation(
        type: 'note.upsert',
        entityId: 'n-pending',
        baseRev: 1,
        payload: {'id': 'n-pending', 'lessonId': 'l-1', 'body': 'Unsynced draft'},
        triggerSync: false,
      );
      await engine.enqueueMutation(
        type: 'progress.upsert',
        entityId: 'l-1',
        payload: {'lessonId': 'l-1', 'positionSeconds': 150},
        triggerSync: false,
      );

      await engine.syncNow();

      expect((await noteLocal.getNote('n-pending'))?.body, 'Unsynced draft');
      expect((await courseLocal.getLessonProgress('l-1'))?.positionSeconds, 150);
      final queue = await engine.getQueuedMutations();
      expect(queue.every((q) => q.attempts == 1), isTrue);
      engine.dispose();
    });

    test('recovers from single INVALID_CURSOR by clearing cursor and re-syncing once', () async {
      await db.setMeta('sync.cursor', 'stale-cursor');
      var pullCalls = 0;

      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        pullCalls++;
        if (pullCalls == 1) {
          expect(options.queryParameters['cursor'], 'stale-cursor');
          return FakeHttpClientAdapter.jsonResponse(
            {
              'success': false,
              'error': {
                'code': ErrorCodes.invalidCursor,
                'message': 'Cursor expired',
                'requestId': 'r-cur',
              },
            },
            statusCode: 400,
          );
        }
        expect(options.queryParameters.containsKey('cursor'), isFalse);
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'fresh-cursor', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      await engine.syncNow();

      expect(pullCalls, 2);
      expect(await db.getMeta('sync.cursor'), 'fresh-cursor');
      expect(engine.state.phase, SyncPhase.idle);
      engine.dispose();
    });

    test('does not infinite-loop when server persistently returns INVALID_CURSOR', () async {
      await db.setMeta('sync.cursor', 'bad-cursor');
      var pullCalls = 0;

      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        pullCalls++;
        return FakeHttpClientAdapter.jsonResponse(
          {
            'success': false,
            'error': {
              'code': ErrorCodes.invalidCursor,
              'message': 'Cursor always invalid',
              'requestId': 'r-cur-$pullCalls',
            },
          },
          statusCode: 400,
        );
      });

      final engine = buildEngine(adapter);
      await engine.syncNow();

      expect(pullCalls, 2);
      expect(engine.state.phase, SyncPhase.error);
      engine.dispose();
    });

    test('restores local enrollment when enrollment.delete is rejected by server', () async {
      await courseLocal.upsertCourses([sampleCourse(id: 'c-1')]);
      await courseLocal.setEnrollmentLocal('c-1', false);

      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        if (options.path == '/sync/push') {
          final body = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
          final m = (body['mutations'] as List).first as Map<String, dynamic>;
          return FakeHttpClientAdapter.jsonResponse({
            'success': true,
            'data': {
              'results': [
                {
                  'mutationId': m['mutationId'],
                  'status': 'rejected',
                  'duplicate': false,
                  'record': null,
                  'error': {'code': ErrorCodes.forbidden, 'message': 'Cannot leave'},
                },
              ],
            },
          });
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'c-del-rej', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      await engine.enqueueMutation(
        type: 'enrollment.delete',
        entityId: 'c-1',
        payload: {'courseId': 'c-1'},
        triggerSync: false,
      );
      await engine.syncNow();

      expect((await courseLocal.getCourse('c-1'))?.isEnrolled, isTrue);
      engine.dispose();
    });

    test('restores local bookmark when bookmark.delete is rejected by server', () async {
      await courseLocal.upsertCourses([sampleCourse(id: 'c-2')]);
      await courseLocal.setBookmarkLocal('c-2', false);

      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        if (options.path == '/sync/push') {
          final body = jsonDecode(utf8.decode(bodyBytes!)) as Map<String, dynamic>;
          final m = (body['mutations'] as List).first as Map<String, dynamic>;
          return FakeHttpClientAdapter.jsonResponse({
            'success': true,
            'data': {
              'results': [
                {
                  'mutationId': m['mutationId'],
                  'status': 'rejected',
                  'duplicate': false,
                  'record': null,
                  'error': {'code': ErrorCodes.forbidden, 'message': 'Rejected'},
                },
              ],
            },
          });
        }
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'c-bm-rej', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      await engine.enqueueMutation(
        type: 'bookmark.delete',
        entityId: 'c-2',
        payload: {'courseId': 'c-2'},
        triggerSync: false,
      );
      await engine.syncNow();

      expect((await courseLocal.getCourse('c-2'))?.isBookmarked, isTrue);
      engine.dispose();
    });

    test('does not throw when disposed while syncNow is in flight', () async {
      final adapter = FakeHttpClientAdapter((options, bodyBytes) async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return FakeHttpClientAdapter.jsonResponse({
          'success': true,
          'data': {'changes': [], 'cursor': 'c-late', 'hasMore': false},
        });
      });

      final engine = buildEngine(adapter);
      final future = engine.syncNow();
      engine.dispose();
      await expectLater(future, completes);
    });
  });
}
