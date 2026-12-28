import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._([this._customPath]);

  static final AppDatabase instance = AppDatabase._();
  static const int _schemaVersion = 1;
  static const String _dbName = 'learnflow_lms.db';

  final String? _customPath;
  Database? _database;

  factory AppDatabase.forPath(String path) => AppDatabase._(path);

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) return existing;
    final fullPath = _customPath ?? p.join(await getDatabasesPath(), _dbName);
    _database = await openDatabase(
      fullPath,
      version: _schemaVersion,
      onCreate: _onCreate,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = OFF');
      },
    );
    return _database!;
  }

  Future<void> close() async {
    final existing = _database;
    _database = null;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE courses (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        category TEXT NOT NULL,
        level TEXT NOT NULL,
        status TEXT NOT NULL,
        thumbnail_url TEXT,
        instructor_id TEXT NOT NULL,
        instructor_name TEXT NOT NULL,
        lesson_count INTEGER NOT NULL DEFAULT 0,
        student_count INTEGER NOT NULL DEFAULT 0,
        is_enrolled INTEGER NOT NULL DEFAULT 0,
        is_bookmarked INTEGER NOT NULL DEFAULT 0,
        price INTEGER NOT NULL DEFAULT 0,
        rating_average REAL,
        rating_count INTEGER NOT NULL DEFAULT 0,
        rev INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE lessons (
        id TEXT PRIMARY KEY,
        course_id TEXT NOT NULL,
        title TEXT NOT NULL,
        type TEXT NOT NULL,
        content TEXT,
        media_id TEXT,
        duration_seconds INTEGER,
        position INTEGER NOT NULL DEFAULT 0,
        is_preview INTEGER NOT NULL DEFAULT 0,
        is_locked INTEGER NOT NULL DEFAULT 0,
        rev INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    batch.execute('CREATE INDEX idx_lessons_course_pos ON lessons(course_id, position)');

    batch.execute('''
      CREATE TABLE enrollments (
        id TEXT PRIMARY KEY,
        course_id TEXT NOT NULL UNIQUE,
        rev INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE progress (
        id TEXT PRIMARY KEY,
        lesson_id TEXT NOT NULL UNIQUE,
        position_seconds INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'in_progress',
        rev INTEGER NOT NULL DEFAULT 0,
        client_updated_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE notes (
        id TEXT PRIMARY KEY,
        lesson_id TEXT NOT NULL,
        body TEXT NOT NULL,
        at_seconds INTEGER,
        rev INTEGER NOT NULL DEFAULT 0,
        is_dirty INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    batch.execute('CREATE INDEX idx_notes_lesson ON notes(lesson_id)');

    batch.execute('''
      CREATE TABLE bookmarks (
        id TEXT PRIMARY KEY,
        course_id TEXT NOT NULL UNIQUE,
        rev INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE sync_queue (
        mutation_id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        base_rev INTEGER,
        payload_json TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    batch.execute('CREATE INDEX idx_sync_queue_created ON sync_queue(created_at)');

    batch.execute('''
      CREATE TABLE sync_conflicts (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        local_payload_json TEXT NOT NULL,
        server_record_json TEXT,
        message TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE downloads (
        lesson_id TEXT PRIMARY KEY,
        course_id TEXT NOT NULL,
        media_id TEXT,
        title TEXT NOT NULL,
        kind TEXT NOT NULL,
        mime_type TEXT NOT NULL,
        file_path TEXT NOT NULL,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        downloaded_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE chat_messages (
        id TEXT PRIMARY KEY,
        seq INTEGER NOT NULL,
        client_id TEXT NOT NULL,
        course_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        user_name TEXT NOT NULL,
        body TEXT NOT NULL,
        created_at TEXT NOT NULL,
        is_pending INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute('CREATE INDEX idx_chat_course_seq ON chat_messages(course_id, seq)');

    batch.execute('''
      CREATE TABLE notifications (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        data_json TEXT NOT NULL,
        read_at TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await batch.commit(noResult: true);
  }

  Future<String?> getMeta(String key, {DatabaseExecutor? executor}) async {
    final exec = executor ?? await database;
    final rows = await exec.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setMeta(
    String key,
    String value, {
    DatabaseExecutor? executor,
  }) async {
    final exec = executor ?? await database;
    await exec.insert(
      'sync_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMeta(String key, {DatabaseExecutor? executor}) async {
    final exec = executor ?? await database;
    await exec.delete('sync_meta', where: 'key = ?', whereArgs: [key]);
  }

  Future<void> clearAllUserTables() async {
    final db = await database;
    await db.transaction((txn) async {
      final tables = [
        'courses',
        'lessons',
        'enrollments',
        'progress',
        'notes',
        'bookmarks',
        'sync_queue',
        'sync_conflicts',
        'sync_meta',
        'downloads',
        'chat_messages',
        'notifications',
      ];
      for (final table in tables) {
        await txn.delete(table);
      }
    });
  }
}
