import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'course_models.dart';

class CourseLocalDataSource {
  CourseLocalDataSource(this._db);

  final AppDatabase _db;
  final _uuid = const Uuid();

  Future<void> upsertCourses(List<CourseModel> courses) async {
    if (courses.isEmpty) return;
    final db = await _db.database;
    final batch = db.batch();
    for (final course in courses) {
      batch.insert(
        'courses',
        course.toDb(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> upsertLessons(List<LessonModel> lessons) async {
    if (lessons.isEmpty) return;
    final db = await _db.database;
    final batch = db.batch();
    for (final lesson in lessons) {
      batch.insert(
        'lessons',
        lesson.toDb(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<CourseModel>> getCourses(CourseFilter filter) async {
    final db = await _db.database;
    final whereClauses = <String>["status = 'published'"];
    final args = <Object?>[];

    if (filter.query.trim().isNotEmpty) {
      final escaped = filter.query
          .trim()
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final q = '%$escaped%';
      whereClauses.add(
        "(title LIKE ? ESCAPE '\\' OR description LIKE ? ESCAPE '\\' OR category LIKE ? ESCAPE '\\' OR instructor_name LIKE ? ESCAPE '\\')",
      );
      args.addAll([q, q, q, q]);
    }
    if (filter.category != null && filter.category!.isNotEmpty) {
      whereClauses.add('category = ?');
      args.add(filter.category);
    }
    if (filter.level != null && filter.level!.isNotEmpty) {
      whereClauses.add('level = ?');
      args.add(filter.level);
    }

    final orderBy = switch (filter.sort) {
      'newest' => 'created_at DESC',
      'oldest' => 'created_at ASC',
      'title' => 'title ASC',
      'rating' => 'COALESCE(rating_average, 0) DESC, rating_count DESC',
      _ => 'student_count DESC, updated_at DESC',
    };

    final rows = await db.query(
      'courses',
      where: whereClauses.join(' AND '),
      whereArgs: args,
      orderBy: orderBy,
    );
    return _hydrateCourses(db, rows);
  }

  Future<List<String>> getCategories() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      "SELECT DISTINCT category FROM courses WHERE status = 'published' ORDER BY category ASC",
    );
    return rows
        .map((r) => (r['category'] ?? '').toString())
        .where((c) => c.isNotEmpty)
        .toList();
  }

  Future<CourseModel?> getCourse(String id) async {
    final db = await _db.database;
    final rows = await db.query(
      'courses',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final hydrated = await _hydrateCourses(db, rows);
    return hydrated.first;
  }

  Future<List<LessonModel>> getLessons(String courseId) async {
    final db = await _db.database;
    final rows = await db.query(
      'lessons',
      where: 'course_id = ?',
      whereArgs: [courseId],
      orderBy: 'position ASC, created_at ASC',
    );
    return rows.map(LessonModel.fromDb).toList();
  }

  Future<LessonModel?> getLesson(String lessonId) async {
    final db = await _db.database;
    final rows = await db.query(
      'lessons',
      where: 'id = ?',
      whereArgs: [lessonId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LessonModel.fromDb(rows.first);
  }

  Future<Map<String, ProgressModel>> getCourseProgressMap(String courseId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT p.* FROM progress p
      INNER JOIN lessons l ON l.id = p.lesson_id
      WHERE l.course_id = ?
      ''',
      [courseId],
    );
    final map = <String, ProgressModel>{};
    for (final row in rows) {
      final progress = ProgressModel.fromDb(row);
      map[progress.lessonId] = progress;
    }
    return map;
  }

  Future<ProgressModel?> getLessonProgress(String lessonId) async {
    final db = await _db.database;
    final rows = await db.query(
      'progress',
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ProgressModel.fromDb(rows.first);
  }

  Future<List<EnrolledCourseSummary>> getEnrolledCourseSummaries() async {
    final db = await _db.database;
    final enrolledRows = await db.rawQuery('''
      SELECT c.*, e.updated_at as enrollment_updated_at
      FROM enrollments e
      INNER JOIN courses c ON c.id = e.course_id
      ORDER BY e.updated_at DESC
    ''');
    final courses = await _hydrateCourses(db, enrolledRows);
    final summaries = <EnrolledCourseSummary>[];

    for (final course in courses) {
      final lessons = await getLessons(course.id);
      final progressMap = await getCourseProgressMap(course.id);
      final completed = lessons
          .where((l) => progressMap[l.id]?.isCompleted == true)
          .length;
      final total = lessons.isNotEmpty ? lessons.length : course.lessonCount;
      final percent = total > 0 ? ((completed * 100) / total).round() : 0;

      LessonModel? nextLesson;
      DateTime? lastActivity;
      for (final p in progressMap.values) {
        if (lastActivity == null || p.updatedAt.isAfter(lastActivity)) {
          lastActivity = p.updatedAt;
        }
      }
      for (final l in lessons) {
        if (progressMap[l.id]?.isCompleted != true) {
          nextLesson = l;
          break;
        }
      }
      nextLesson ??= lessons.isNotEmpty ? lessons.first : null;

      summaries.add(
        EnrolledCourseSummary(
          course: course,
          totalLessons: total,
          completedLessons: completed,
          percent: percent.clamp(0, 100),
          nextLesson: nextLesson,
          lastUpdatedAt: lastActivity,
        ),
      );
    }

    summaries.sort((a, b) {
      final at = a.lastUpdatedAt;
      final bt = b.lastUpdatedAt;
      if (at == null && bt == null) return 0;
      if (at == null) return 1;
      if (bt == null) return -1;
      return bt.compareTo(at);
    });
    return summaries;
  }

  Future<List<CourseModel>> getBookmarkedCourses() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT c.*
      FROM bookmarks b
      INNER JOIN courses c ON c.id = b.course_id
      ORDER BY b.created_at DESC
    ''');
    return _hydrateCourses(db, rows);
  }

  Future<void> setEnrollmentLocal(String courseId, bool enrolled) async {
    final db = await _db.database;
    final now = DateTime.now().toUtc().toIso8601String();
    if (enrolled) {
      await db.insert(
        'enrollments',
        {
          'id': _uuid.v4(),
          'course_id': courseId,
          'rev': 0,
          'created_at': now,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await db.update(
        'courses',
        {'is_enrolled': 1},
        where: 'id = ?',
        whereArgs: [courseId],
      );
    } else {
      await db.delete(
        'enrollments',
        where: 'course_id = ?',
        whereArgs: [courseId],
      );
      await db.update(
        'courses',
        {'is_enrolled': 0},
        where: 'id = ?',
        whereArgs: [courseId],
      );
    }
  }

  Future<void> setBookmarkLocal(String courseId, bool bookmarked) async {
    final db = await _db.database;
    final now = DateTime.now().toUtc().toIso8601String();
    if (bookmarked) {
      await db.insert(
        'bookmarks',
        {
          'id': _uuid.v4(),
          'course_id': courseId,
          'rev': 0,
          'created_at': now,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await db.update(
        'courses',
        {'is_bookmarked': 1},
        where: 'id = ?',
        whereArgs: [courseId],
      );
    } else {
      await db.delete(
        'bookmarks',
        where: 'course_id = ?',
        whereArgs: [courseId],
      );
      await db.update(
        'courses',
        {'is_bookmarked': 0},
        where: 'id = ?',
        whereArgs: [courseId],
      );
    }
  }

  Future<ProgressModel> upsertProgressLocal({
    required String lessonId,
    required int positionSeconds,
    bool? completed,
  }) async {
    final db = await _db.database;
    final existing = await getLessonProgress(lessonId);
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();
    final isCompleted =
        completed == true || (completed == null && existing?.isCompleted == true);
    final status = isCompleted ? 'completed' : 'in_progress';
    final id = existing?.id ?? _uuid.v4();
    final rev = existing?.rev ?? 0;

    final safePosition = positionSeconds < 0 ? 0 : positionSeconds;
    await db.insert(
      'progress',
      {
        'id': id,
        'lesson_id': lessonId,
        'position_seconds': safePosition,
        'status': status,
        'rev': rev,
        'client_updated_at': nowIso,
        'updated_at': nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    return ProgressModel(
      id: id,
      lessonId: lessonId,
      positionSeconds: safePosition,
      status: status,
      rev: rev,
      clientUpdatedAt: now,
      updatedAt: now,
    );
  }

  Future<List<CourseModel>> _hydrateCourses(
    Database db,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty) return const [];
    final enrolledRows = await db.query('enrollments', columns: ['course_id']);
    final bookmarkRows = await db.query('bookmarks', columns: ['course_id']);
    final lessonCountsRaw = await db.rawQuery(
      'SELECT course_id, COUNT(*) as cnt FROM lessons GROUP BY course_id',
    );

    final enrolledIds = enrolledRows.map((r) => r['course_id'] as String).toSet();
    final bookmarkedIds =
        bookmarkRows.map((r) => r['course_id'] as String).toSet();
    final lessonCounts = <String, int>{
      for (final r in lessonCountsRaw)
        r['course_id'] as String: (r['cnt'] as int?) ?? 0,
    };

    return rows.map((row) {
      final id = row['id'] as String;
      return CourseModel.fromDb(
        row,
        isEnrolledOverride: enrolledIds.contains(id),
        isBookmarkedOverride: bookmarkedIds.contains(id),
        lessonCountOverride: lessonCounts[id],
      );
    }).toList();
  }
}
