import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import 'message_model.dart';

class ChatRepository {
  ChatRepository(this._api, this._db);

  final ApiClient _api;
  final AppDatabase _db;

  Future<List<ChatMessageModel>> getCachedMessages(String courseId) async {
    final db = await _db.database;
    final rows = await db.query(
      'chat_messages',
      where: 'course_id = ?',
      whereArgs: [courseId],
      orderBy: 'seq ASC, created_at ASC',
    );
    return rows.map(ChatMessageModel.fromDb).toList();
  }

  Future<void> cacheMessages(List<ChatMessageModel> messages) async {
    if (messages.isEmpty) return;
    final db = await _db.database;
    final batch = db.batch();
    for (final m in messages) {
      batch.insert(
        'chat_messages',
        m.toDb(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteCachedMessage(String id) async {
    final db = await _db.database;
    await db.delete('chat_messages', where: 'id = ?', whereArgs: [id]);
  }

  Future<CursorData<ChatMessageModel>> fetchMessages({
    required String courseId,
    int? before,
    int? after,
    int limit = 40,
  }) async {
    final data = await _api.getCursorList(
      '/courses/$courseId/messages',
      queryParameters: {
        'before': ?before,
        'after': ?after,
        'limit': limit,
      },
      fromJson: ChatMessageModel.fromJson,
    );
    await cacheMessages(data.items);
    return data;
  }

  Future<ChatMessageModel> sendMessage({
    required String courseId,
    required String body,
    required String clientId,
  }) async {
    final msg = await _api.postData(
      '/courses/$courseId/messages',
      body: {'body': body.trim(), 'clientId': clientId},
      parser: (data) =>
          ChatMessageModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
    await cacheMessages([msg]);
    return msg;
  }

  Future<void> deleteMessage(String messageId) async {
    await _api.delete('/messages/$messageId');
    await deleteCachedMessage(messageId);
  }
}
