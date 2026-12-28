import 'dart:async';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../config/app_config.dart';
import '../database/app_database.dart';
import '../errors/api_error.dart';
import '../errors/error_codes.dart';
import '../network/api_client.dart';
import '../network/connectivity_service.dart';
import '../storage/local_preferences.dart';
import 'sync_models.dart';

class SyncEngine {
  SyncEngine({
    required this._db,
    required this._apiClient,
    required this._connectivityService,
    required this._prefs,
  }) {
    _connectivitySub = _connectivityService.onlineStream.listen((online) {
      _updateState(
        _state.copyWith(
          isOnline: online,
          phase: online ? SyncPhase.idle : SyncPhase.offline,
        ),
      );
      if (online) {
        syncNow();
      }
    });
  }

  static const _cursorMetaKey = 'sync.cursor';

  final AppDatabase _db;
  final ApiClient _apiClient;
  final ConnectivityService _connectivityService;
  final LocalPreferences _prefs;
  final _uuid = const Uuid();

  final _stateController = StreamController<SyncSnapshot>.broadcast();
  final _dataChangedController = StreamController<String>.broadcast();
  final _rejectedMessageController = StreamController<String>.broadcast();
  StreamSubscription<bool>? _connectivitySub;

  SyncSnapshot _state = SyncSnapshot.initial;
  bool _isSyncing = false;
  bool _syncRequestedAgain = false;
  bool _disposed = false;

  SyncSnapshot get state => _state;
  Stream<SyncSnapshot> get stateStream => _stateController.stream;
  Stream<String> get dataChangedStream => _dataChangedController.stream;
  Stream<String> get rejectedMessageStream => _rejectedMessageController.stream;

  Future<void> initialize() async {
    final pending = await getPendingCount();
    final conflicts = await getConflictCount();
    final online = _connectivityService.isOnline;
    _updateState(
      SyncSnapshot(
        phase: online ? SyncPhase.idle : SyncPhase.offline,
        pendingCount: pending,
        conflictCount: conflicts,
        isOnline: online,
        lastSyncedAt: _prefs.lastSyncedAt,
      ),
    );
  }

  Future<void> enqueueMutation({
    required String type,
    required String entityId,
    required Map<String, dynamic> payload,
    int? baseRev,
    bool triggerSync = true,
  }) async {
    final database = await _db.database;
    final mutationId = _uuid.v4();
    await database.insert('sync_queue', {
      'mutation_id': mutationId,
      'type': type,
      'entity_id': entityId,
      'base_rev': baseRev,
      'payload_json': jsonEncode(payload),
      'attempts': 0,
      'last_error': null,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    await _refreshCounts();
    if (triggerSync && _connectivityService.isOnline) {
      unawaited(syncNow());
    }
  }

  Future<void> syncNow({
    bool resetCursor = false,
    bool isCursorResetRetry = false,
  }) async {
    if (_disposed) return;
    if (!_connectivityService.isOnline) {
      _updateState(
        _state.copyWith(isOnline: false, phase: SyncPhase.offline),
      );
      return;
    }
    if (_isSyncing) {
      _syncRequestedAgain = true;
      return;
    }
    _isSyncing = true;
    _updateState(
      _state.copyWith(
        phase: SyncPhase.syncing,
        isOnline: true,
        clearError: true,
      ),
    );

    try {
      if (resetCursor) {
        await _db.deleteMeta(_cursorMetaKey);
      }
      await _pushQueue();
      await _pullChanges();
      if (_disposed) return;
      final now = DateTime.now();
      await _prefs.setLastSyncedAt(now);
      final pending = await getPendingCount();
      final conflicts = await getConflictCount();
      _updateState(
        _state.copyWith(
          phase: SyncPhase.idle,
          pendingCount: pending,
          conflictCount: conflicts,
          lastSyncedAt: now,
          clearError: true,
        ),
      );
      _emitDataChanged('sync.completed');
    } on AppException catch (e) {
      if (_disposed) return;
      if (e.code == ErrorCodes.invalidCursor && !isCursorResetRetry) {
        await _db.deleteMeta(_cursorMetaKey);
        _isSyncing = false;
        await syncNow(resetCursor: false, isCursorResetRetry: true);
        return;
      }
      final pending = await getPendingCount();
      final conflicts = await getConflictCount();
      _updateState(
        _state.copyWith(
          phase: e.isOfflineOrNetwork ? SyncPhase.offline : SyncPhase.error,
          isOnline: !e.isOfflineOrNetwork,
          pendingCount: pending,
          conflictCount: conflicts,
          lastError: e.userFriendlyMessage,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      final pending = await getPendingCount();
      final conflicts = await getConflictCount();
      _updateState(
        _state.copyWith(
          phase: SyncPhase.error,
          pendingCount: pending,
          conflictCount: conflicts,
          lastError: 'Sync paused. Will retry automatically.',
        ),
      );
    } finally {
      _isSyncing = false;
      if (!_disposed && _syncRequestedAgain && _connectivityService.isOnline) {
        _syncRequestedAgain = false;
        unawaited(syncNow());
      } else {
        _syncRequestedAgain = false;
      }
    }
  }

  Future<void> _pushQueue() async {
    final database = await _db.database;
    while (true) {
      final rows = await database.query(
        'sync_queue',
        orderBy: 'created_at ASC',
        limit: AppConfig.syncPushBatchSize,
      );
      if (rows.isEmpty) break;
      final mutations = rows.map(QueuedMutation.fromDb).toList();
      final mutationsById = {for (final m in mutations) m.mutationId: m};

      final results = await _apiClient.postData<List<Map<String, dynamic>>>(
        '/sync/push',
        body: {
          'mutations': mutations.map((m) => m.toApiJson()).toList(),
        },
        parser: (data) {
          if (data is Map && data['results'] is List) {
            return (data['results'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
          return const [];
        },
      );

      await database.transaction((txn) async {
        for (final result in results) {
          final mutationId = result['mutationId']?.toString() ?? '';
          final status = result['status']?.toString() ?? '';
          final record = result['record'] is Map
              ? Map<String, dynamic>.from(result['record'] as Map)
              : null;
          final errorMap = result['error'] is Map
              ? Map<String, dynamic>.from(result['error'] as Map)
              : null;
          final mutation = mutationsById[mutationId];
          if (mutation == null) continue;

          if (status == 'applied') {
            await txn.delete(
              'sync_queue',
              where: 'mutation_id = ?',
              whereArgs: [mutationId],
            );
            if (record != null) {
              await _applyMutationRecord(txn, mutation.type, record);
            }
          } else if (status == 'conflict') {
            await txn.delete(
              'sync_queue',
              where: 'mutation_id = ?',
              whereArgs: [mutationId],
            );
            if (record != null) {
              await _applyMutationRecord(txn, mutation.type, record);
            }
            if (mutation.type.startsWith('note.')) {
              await txn.insert('sync_conflicts', {
                'id': _uuid.v4(),
                'entity_type': 'note',
                'entity_id': mutation.entityId,
                'local_payload_json': jsonEncode(mutation.payload),
                'server_record_json': record == null ? null : jsonEncode(record),
                'message':
                    errorMap?['message']?.toString() ??
                    'Your note conflicted with a newer version.',
                'created_at': DateTime.now().toUtc().toIso8601String(),
              });
            }
          } else if (status == 'rejected') {
            await txn.delete(
              'sync_queue',
              where: 'mutation_id = ?',
              whereArgs: [mutationId],
            );
            await _rollbackRejectedMutation(txn, mutation);
            final message =
                errorMap?['message']?.toString() ??
                'An offline change could not be applied.';
            _emitRejectedMessage(message);
          } else {
            await txn.update(
              'sync_queue',
              {
                'attempts': mutation.attempts + 1,
                'last_error': errorMap?['message']?.toString(),
              },
              where: 'mutation_id = ?',
              whereArgs: [mutationId],
            );
          }
        }
      });

      if (rows.length < AppConfig.syncPushBatchSize) break;
    }
  }

  Future<void> _pullChanges() async {
    final database = await _db.database;
    var cursor = await _db.getMeta(_cursorMetaKey, executor: database);
    var hasMore = true;
    var pagesPulled = 0;

    while (hasMore && pagesPulled < 50) {
      pagesPulled++;
      final result = await _apiClient.getData<Map<String, dynamic>>(
        '/sync/pull',
        queryParameters: {
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
          'limit': AppConfig.syncPullLimit,
        },
        parser: (data) =>
            data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{},
      );

      final changesRaw = result['changes'];
      final changes = changesRaw is List
          ? changesRaw
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : const <Map<String, dynamic>>[];
      final nextCursor = result['cursor']?.toString();
      hasMore = result['hasMore'] == true;

      await database.transaction((txn) async {
        final queuedRows = await txn.query(
          'sync_queue',
          columns: ['type', 'entity_id'],
        );
        final pendingNoteIds = queuedRows
            .where((r) => (r['type'] as String).startsWith('note.'))
            .map((r) => r['entity_id'] as String)
            .toSet();
        final pendingProgressIds = queuedRows
            .where((r) => r['type'] == 'progress.upsert')
            .map((r) => r['entity_id'] as String)
            .toSet();

        for (final change in changes) {
          final entity = change['entity']?.toString() ?? '';
          final id = change['id']?.toString() ?? '';
          final op = change['op']?.toString() ?? '';
          final record = change['record'] is Map
              ? Map<String, dynamic>.from(change['record'] as Map)
              : null;

          if (entity == 'note' && pendingNoteIds.contains(id)) continue;
          if (entity == 'progress' &&
              record != null &&
              pendingProgressIds.contains(record['lessonId']?.toString())) {
            continue;
          }

          await _applyChange(txn, entity, id, op, record);
        }

        if (nextCursor != null && nextCursor.isNotEmpty) {
          await _db.setMeta(_cursorMetaKey, nextCursor, executor: txn);
        }
      });

      if (nextCursor == null || nextCursor == cursor) break;
      cursor = nextCursor;
    }
  }

  Future<void> _rollbackRejectedMutation(
    Transaction txn,
    QueuedMutation mutation,
  ) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    switch (mutation.type) {
      case 'enrollment.upsert':
        await txn.delete(
          'enrollments',
          where: 'course_id = ?',
          whereArgs: [mutation.entityId],
        );
        await txn.update(
          'courses',
          {'is_enrolled': 0},
          where: 'id = ?',
          whereArgs: [mutation.entityId],
        );
      case 'enrollment.delete':
        await txn.insert(
          'enrollments',
          {
            'id': _uuid.v4(),
            'course_id': mutation.entityId,
            'rev': 0,
            'created_at': nowIso,
            'updated_at': nowIso,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        await txn.update(
          'courses',
          {'is_enrolled': 1},
          where: 'id = ?',
          whereArgs: [mutation.entityId],
        );
      case 'bookmark.upsert':
        await txn.delete(
          'bookmarks',
          where: 'course_id = ?',
          whereArgs: [mutation.entityId],
        );
        await txn.update(
          'courses',
          {'is_bookmarked': 0},
          where: 'id = ?',
          whereArgs: [mutation.entityId],
        );
      case 'bookmark.delete':
        await txn.insert(
          'bookmarks',
          {
            'id': _uuid.v4(),
            'course_id': mutation.entityId,
            'rev': 0,
            'created_at': nowIso,
            'updated_at': nowIso,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        await txn.update(
          'courses',
          {'is_bookmarked': 1},
          where: 'id = ?',
          whereArgs: [mutation.entityId],
        );
      case 'note.upsert':
        if (mutation.baseRev == null) {
          await txn.delete(
            'notes',
            where: 'id = ?',
            whereArgs: [mutation.entityId],
          );
        }
    }
  }

  Future<void> _applyMutationRecord(
    Transaction txn,
    String mutationType,
    Map<String, dynamic> record,
  ) async {
    final entity = mutationType.split('.').first;
    final id = record['id']?.toString() ?? '';
    await _applyChange(txn, entity, id, 'upsert', record);
  }

  Future<void> _applyChange(
    Transaction txn,
    String entity,
    String id,
    String op,
    Map<String, dynamic>? record,
  ) async {
    switch (entity) {
      case 'course':
        if (op == 'delete') {
          await txn.delete('courses', where: 'id = ?', whereArgs: [id]);
        } else if (record != null) {
          await txn.insert(
            'courses',
            {
              'id': record['id'],
              'title': record['title'] ?? '',
              'description': record['description'] ?? '',
              'category': record['category'] ?? 'General',
              'level': record['level'] ?? 'beginner',
              'status': record['status'] ?? 'published',
              'thumbnail_url': record['thumbnailUrl'],
              'instructor_id': record['instructorId'] ?? '',
              'instructor_name': record['instructorName'] ?? '',
              'lesson_count': (record['lessonCount'] as num?)?.toInt() ?? 0,
              'student_count': (record['studentCount'] as num?)?.toInt() ?? 0,
              'is_enrolled': record['isEnrolled'] == true ? 1 : 0,
              'is_bookmarked': record['isBookmarked'] == true ? 1 : 0,
              'price': (record['price'] as num?)?.toInt() ?? 0,
              'rating_average': (record['ratingAverage'] as num?)?.toDouble(),
              'rating_count': (record['ratingCount'] as num?)?.toInt() ?? 0,
              'rev': (record['rev'] as num?)?.toInt() ?? 0,
              'created_at':
                  record['createdAt'] ?? DateTime.now().toIso8601String(),
              'updated_at':
                  record['updatedAt'] ?? DateTime.now().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      case 'lesson':
        if (op == 'delete') {
          await txn.delete('lessons', where: 'id = ?', whereArgs: [id]);
        } else if (record != null) {
          await txn.insert(
            'lessons',
            {
              'id': record['id'],
              'course_id': record['courseId'] ?? '',
              'title': record['title'] ?? '',
              'type': record['type'] ?? 'article',
              'content': record['content'],
              'media_id': record['mediaId'],
              'duration_seconds': (record['durationSeconds'] as num?)?.toInt(),
              'position': (record['position'] as num?)?.toInt() ?? 0,
              'is_preview': record['isPreview'] == true ? 1 : 0,
              'is_locked': record['isLocked'] == true ? 1 : 0,
              'rev': (record['rev'] as num?)?.toInt() ?? 0,
              'created_at':
                  record['createdAt'] ?? DateTime.now().toIso8601String(),
              'updated_at':
                  record['updatedAt'] ?? DateTime.now().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      case 'enrollment':
        if (op == 'delete') {
          await txn.delete('enrollments', where: 'id = ?', whereArgs: [id]);
        } else if (record != null) {
          await txn.insert(
            'enrollments',
            {
              'id': record['id'],
              'course_id': record['courseId'] ?? '',
              'rev': (record['rev'] as num?)?.toInt() ?? 0,
              'created_at':
                  record['createdAt'] ?? DateTime.now().toIso8601String(),
              'updated_at':
                  record['updatedAt'] ?? DateTime.now().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      case 'progress':
        if (op == 'delete') {
          await txn.delete('progress', where: 'id = ?', whereArgs: [id]);
        } else if (record != null) {
          await txn.insert(
            'progress',
            {
              'id': record['id'],
              'lesson_id': record['lessonId'] ?? '',
              'position_seconds':
                  (record['positionSeconds'] as num?)?.toInt() ?? 0,
              'status': record['status'] ?? 'in_progress',
              'rev': (record['rev'] as num?)?.toInt() ?? 0,
              'client_updated_at':
                  record['clientUpdatedAt'] ?? DateTime.now().toIso8601String(),
              'updated_at':
                  record['updatedAt'] ?? DateTime.now().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      case 'note':
        if (op == 'delete') {
          await txn.delete('notes', where: 'id = ?', whereArgs: [id]);
        } else if (record != null) {
          await txn.insert(
            'notes',
            {
              'id': record['id'],
              'lesson_id': record['lessonId'] ?? '',
              'body': record['body'] ?? '',
              'at_seconds': (record['atSeconds'] as num?)?.toInt(),
              'rev': (record['rev'] as num?)?.toInt() ?? 0,
              'is_dirty': 0,
              'created_at':
                  record['createdAt'] ?? DateTime.now().toIso8601String(),
              'updated_at':
                  record['updatedAt'] ?? DateTime.now().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      case 'bookmark':
        if (op == 'delete') {
          await txn.delete('bookmarks', where: 'id = ?', whereArgs: [id]);
        } else if (record != null) {
          await txn.insert(
            'bookmarks',
            {
              'id': record['id'],
              'course_id': record['courseId'] ?? '',
              'rev': (record['rev'] as num?)?.toInt() ?? 0,
              'created_at':
                  record['createdAt'] ?? DateTime.now().toIso8601String(),
              'updated_at':
                  record['updatedAt'] ?? DateTime.now().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
    }
  }

  Future<int> getPendingCount() async {
    final db = await _db.database;
    final res = await db.rawQuery('SELECT COUNT(*) as c FROM sync_queue');
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<int> getConflictCount() async {
    final db = await _db.database;
    final res = await db.rawQuery('SELECT COUNT(*) as c FROM sync_conflicts');
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<List<QueuedMutation>> getQueuedMutations() async {
    final db = await _db.database;
    final rows = await db.query('sync_queue', orderBy: 'created_at DESC');
    return rows.map(QueuedMutation.fromDb).toList();
  }

  Future<List<SyncConflict>> getConflicts() async {
    final db = await _db.database;
    final rows = await db.query('sync_conflicts', orderBy: 'created_at DESC');
    return rows.map(SyncConflict.fromDb).toList();
  }

  Future<void> resolveConflictKeepServer(String conflictId) async {
    final db = await _db.database;
    await db.delete('sync_conflicts', where: 'id = ?', whereArgs: [conflictId]);
    await _refreshCounts();
    _dataChangedController.add('conflict.resolved');
  }

  Future<void> resolveConflictKeepLocal(SyncConflict conflict) async {
    final db = await _db.database;
    final serverRev = (conflict.serverRecord?['rev'] as num?)?.toInt();
    final body = conflict.localPayload['body']?.toString() ?? '';
    final lessonId = conflict.localPayload['lessonId']?.toString() ?? '';
    final atSeconds = (conflict.localPayload['atSeconds'] as num?)?.toInt();
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      await txn.delete(
        'sync_conflicts',
        where: 'id = ?',
        whereArgs: [conflict.id],
      );
      if (conflict.entityType == 'note' && body.isNotEmpty) {
        await txn.insert(
          'notes',
          {
            'id': conflict.entityId,
            'lesson_id': lessonId,
            'body': body,
            'at_seconds': atSeconds,
            'rev': serverRev ?? 0,
            'is_dirty': 1,
            'created_at': nowIso,
            'updated_at': nowIso,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    await enqueueMutation(
      type: 'note.upsert',
      entityId: conflict.entityId,
      baseRev: serverRev,
      payload: {
        'id': conflict.entityId,
        'lessonId': lessonId,
        'body': body,
        'atSeconds': atSeconds,
      },
    );
    _dataChangedController.add('conflict.resolved');
  }

  Future<void> discardMutation(String mutationId) async {
    final db = await _db.database;
    await db.delete(
      'sync_queue',
      where: 'mutation_id = ?',
      whereArgs: [mutationId],
    );
    await _refreshCounts();
  }

  Future<void> _refreshCounts() async {
    final pending = await getPendingCount();
    final conflicts = await getConflictCount();
    _updateState(
      _state.copyWith(pendingCount: pending, conflictCount: conflicts),
    );
  }

  void _updateState(SyncSnapshot next) {
    _state = next;
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  void _emitDataChanged(String event) {
    if (!_disposed && !_dataChangedController.isClosed) {
      _dataChangedController.add(event);
    }
  }

  void _emitRejectedMessage(String message) {
    if (!_disposed && !_rejectedMessageController.isClosed) {
      _rejectedMessageController.add(message);
    }
  }

  void dispose() {
    _disposed = true;
    _connectivitySub?.cancel();
    _stateController.close();
    _dataChangedController.close();
    _rejectedMessageController.close();
  }
}
