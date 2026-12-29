import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import 'note_model.dart';

class NoteLocalDataSource {
  NoteLocalDataSource(this._db);

  final AppDatabase _db;

  Future<List<NoteModel>> getNotes({String? lessonId, String? query}) async {
    final db = await _db.database;
    final where = <String>[];
    final args = <Object?>[];

    if (lessonId != null && lessonId.isNotEmpty) {
      where.add('n.lesson_id = ?');
      args.add(lessonId);
    }
    if (query != null && query.trim().isNotEmpty) {
      final escaped = query
          .trim()
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final q = '%$escaped%';
      where.add(
        "(n.body LIKE ? ESCAPE '\\' OR l.title LIKE ? ESCAPE '\\' OR c.title LIKE ? ESCAPE '\\')",
      );
      args.addAll([q, q, q]);
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.rawQuery(
      '''
      SELECT n.*, l.title as lesson_title, l.course_id as course_id, c.title as course_title
      FROM notes n
      LEFT JOIN lessons l ON l.id = n.lesson_id
      LEFT JOIN courses c ON c.id = l.course_id
      $whereSql
      ORDER BY n.updated_at DESC
      ''',
      args,
    );
    return rows.map(NoteModel.fromDb).toList();
  }

  Future<NoteModel?> getNote(String id) async {
    final db = await _db.database;
    final rows = await db.query(
      'notes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return NoteModel.fromDb(rows.first);
  }

  Future<void> upsertLocal({
    required String id,
    required String lessonId,
    required String body,
    int? atSeconds,
    required int rev,
  }) async {
    final db = await _db.database;
    final existing = await getNote(id);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'notes',
      {
        'id': id,
        'lesson_id': lessonId,
        'body': body,
        'at_seconds': atSeconds,
        'rev': rev,
        'is_dirty': 1,
        'created_at': existing?.createdAt.toUtc().toIso8601String() ?? nowIso,
        'updated_at': nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteLocal(String id) async {
    final db = await _db.database;
    await db.delete('notes', where: 'id = ?', whereArgs: [id]);
  }
}
