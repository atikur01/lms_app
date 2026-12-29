import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/di/core_providers.dart';
import '../../../core/network/api_client.dart';
import 'notification_model.dart';

class NotificationRepository {
  NotificationRepository(this._api, this._db);

  final ApiClient _api;
  final AppDatabase _db;

  Future<List<NotificationModel>> getCached() async {
    final db = await _db.database;
    final rows = await db.query('notifications', orderBy: 'created_at DESC');
    return rows.map(NotificationModel.fromDb).toList();
  }

  Future<List<NotificationModel>> fetchAndCache() async {
    final page = await _api.getPaginated(
      '/notifications',
      queryParameters: {'page': 1, 'limit': 50},
      fromJson: NotificationModel.fromJson,
    );
    final db = await _db.database;
    final batch = db.batch();
    for (final n in page.items) {
      batch.insert(
        'notifications',
        n.toDb(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
    return page.items;
  }

  Future<int> getUnreadCount() async {
    return _api.getData(
      '/notifications/unread-count',
      parser: (data) =>
          data is Map ? (data['count'] as num?)?.toInt() ?? 0 : 0,
    );
  }

  Future<void> markRead(String id) async {
    await _api.postData('/notifications/$id/read', parser: (_) => null);
    final db = await _db.database;
    await db.update(
      'notifications',
      {'read_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markAllRead() async {
    await _api.postData('/notifications/read-all', parser: (_) => null);
    final db = await _db.database;
    await db.update(
      'notifications',
      {'read_at': DateTime.now().toUtc().toIso8601String()},
      where: 'read_at IS NULL',
    );
  }
}

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepository(
    ref.watch(apiClientProvider),
    ref.watch(appDatabaseProvider),
  );
});

final notificationsProvider =
    FutureProvider.autoDispose<List<NotificationModel>>((ref) async {
      final repo = ref.watch(notificationRepositoryProvider);
      if (ref.watch(connectivityServiceProvider).isOnline) {
        try {
          return await repo.fetchAndCache();
        } catch (_) {
          return repo.getCached();
        }
      }
      return repo.getCached();
    });

final unreadNotificationCountProvider = FutureProvider<int>((ref) async {
  ref.watch(wsEventsProvider);
  if (!ref.watch(connectivityServiceProvider).isOnline) {
    final cached = await ref.watch(notificationRepositoryProvider).getCached();
    return cached.where((n) => !n.isRead).length;
  }
  try {
    return await ref.watch(notificationRepositoryProvider).getUnreadCount();
  } catch (_) {
    final cached = await ref.watch(notificationRepositoryProvider).getCached();
    return cached.where((n) => !n.isRead).length;
  }
});
