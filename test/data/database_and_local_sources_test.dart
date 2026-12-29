import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/database/app_database.dart';
import 'package:lms_app/features/courses/data/course_local_data_source.dart';
import 'package:lms_app/features/courses/data/course_models.dart';
import 'package:lms_app/features/notes/data/note_local_data_source.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_doubles.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late AppDatabase db;
  late CourseLocalDataSource courseLocal;
  late NoteLocalDataSource noteLocal;

  setUp(() async {
    db = AppDatabase.forPath(inMemoryDatabasePath);
    await db.database;
    courseLocal = CourseLocalDataSource(db);
    noteLocal = NoteLocalDataSource(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('CourseLocalDataSource (real SQLite)', () {
    test('hydrates enrollment, bookmark, and lesson counts from relational tables instead of stale snapshots', () async {
      await courseLocal.upsertCourses([
        sampleCourse(
          id: 'c-1',
          isEnrolled: false,
          isBookmarked: false,
          lessonCount: 99,
        ),
      ]);
      await courseLocal.upsertLessons([
        sampleLesson(id: 'l-1', courseId: 'c-1', position: 0),
        sampleLesson(id: 'l-2', courseId: 'c-1', position: 1),
      ]);
      await courseLocal.setEnrollmentLocal('c-1', true);
      await courseLocal.setBookmarkLocal('c-1', true);

      final hydrated = await courseLocal.getCourse('c-1');
      expect(hydrated, isNotNull);
      expect(hydrated!.isEnrolled, isTrue);
      expect(hydrated.isBookmarked, isTrue);
      expect(hydrated.lessonCount, 2);

      await courseLocal.setBookmarkLocal('c-1', false);
      await courseLocal.setEnrollmentLocal('c-1', false);

      final after = await courseLocal.getCourse('c-1');
      expect(after!.isEnrolled, isFalse);
      expect(after.isBookmarked, isFalse);
    });

    test('filters by query, category, level, and sorts accurately', () async {
      await courseLocal.upsertCourses([
        sampleCourse(
          id: 'c-a',
          title: 'Dart Basics',
          category: 'Mobile',
          level: 'beginner',
          studentCount: 50,
          ratingAverage: 4.2,
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        sampleCourse(
          id: 'c-b',
          title: 'Advanced Flutter',
          category: 'Mobile',
          level: 'advanced',
          studentCount: 300,
          ratingAverage: 4.9,
          createdAt: DateTime.utc(2026, 6, 1),
        ),
        sampleCourse(
          id: 'c-c',
          title: 'Node API Design',
          category: 'Backend',
          level: 'intermediate',
          studentCount: 150,
          ratingAverage: 4.5,
          createdAt: DateTime.utc(2026, 9, 1),
        ),
      ]);

      final popular = await courseLocal.getCourses(const CourseFilter(sort: 'popular'));
      expect(popular.map((c) => c.id), ['c-b', 'c-c', 'c-a']);

      final newest = await courseLocal.getCourses(const CourseFilter(sort: 'newest'));
      expect(newest.map((c) => c.id), ['c-c', 'c-b', 'c-a']);

      final oldest = await courseLocal.getCourses(const CourseFilter(sort: 'oldest'));
      expect(oldest.map((c) => c.id), ['c-a', 'c-b', 'c-c']);

      final rating = await courseLocal.getCourses(const CourseFilter(sort: 'rating'));
      expect(rating.map((c) => c.id), ['c-b', 'c-c', 'c-a']);

      final byTitle = await courseLocal.getCourses(const CourseFilter(sort: 'title'));
      expect(byTitle.map((c) => c.id), ['c-b', 'c-a', 'c-c']);

      final filtered = await courseLocal.getCourses(
        const CourseFilter(category: 'Mobile', level: 'advanced'),
      );
      expect(filtered.map((c) => c.id), ['c-b']);

      final searched = await courseLocal.getCourses(
        const CourseFilter(query: 'Flutter'),
      );
      expect(searched.map((c) => c.id), ['c-b']);

      final categories = await courseLocal.getCategories();
      expect(categories, ['Backend', 'Mobile']);
    });

    test('escapes SQL LIKE wildcards safely in course search', () async {
      await courseLocal.upsertCourses([
        sampleCourse(id: 'c-1', title: '100% Pure Dart'),
        sampleCourse(id: 'c-2', title: 'Flutter Widgets'),
      ]);

      final percentMatches = await courseLocal.getCourses(
        const CourseFilter(query: '%'),
      );
      expect(percentMatches.map((c) => c.id), ['c-1']);
    });

    test('computes enrolled course summaries, progress percentage, and next lesson order', () async {
      await courseLocal.upsertCourses([
        sampleCourse(id: 'c-1', title: 'Course One'),
        sampleCourse(id: 'c-2', title: 'Course Two'),
      ]);
      await courseLocal.upsertLessons([
        sampleLesson(id: 'l-1', courseId: 'c-1', position: 0, title: 'L1'),
        sampleLesson(id: 'l-2', courseId: 'c-1', position: 1, title: 'L2'),
        sampleLesson(id: 'l-3', courseId: 'c-2', position: 0, title: 'L3'),
      ]);
      await courseLocal.setEnrollmentLocal('c-1', true);
      await courseLocal.setEnrollmentLocal('c-2', true);

      await courseLocal.upsertProgressLocal(
        lessonId: 'l-1',
        positionSeconds: 120,
        completed: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await courseLocal.upsertProgressLocal(
        lessonId: 'l-3',
        positionSeconds: 45,
        completed: false,
      );

      final summaries = await courseLocal.getEnrolledCourseSummaries();
      expect(summaries.first.course.id, 'c-2');
      expect(summaries.first.percent, 0);
      expect(summaries.first.nextLesson?.id, 'l-3');

      final c1 = summaries.firstWhere((s) => s.course.id == 'c-1');
      expect(c1.completedLessons, 1);
      expect(c1.totalLessons, 2);
      expect(c1.percent, 50);
      expect(c1.nextLesson?.id, 'l-2');
    });

    test('upsertProgressLocal preserves completed state on null and clamps negative position', () async {
      await courseLocal.upsertProgressLocal(
        lessonId: 'l-1',
        positionSeconds: 200,
        completed: true,
      );
      final kept = await courseLocal.upsertProgressLocal(
        lessonId: 'l-1',
        positionSeconds: -15,
      );
      expect(kept.isCompleted, isTrue);
      expect(kept.positionSeconds, 0);

      final undone = await courseLocal.upsertProgressLocal(
        lessonId: 'l-1',
        positionSeconds: 50,
        completed: false,
      );
      expect(undone.isCompleted, isFalse);
      expect(undone.positionSeconds, 50);
    });

    test('clearAllUserTables wipes every table including sync_meta cleanly', () async {
      await courseLocal.upsertCourses([sampleCourse()]);
      await db.setMeta('sync.cursor', 'cursor-123');
      await noteLocal.upsertLocal(
        id: 'n-1',
        lessonId: 'l-1',
        body: 'hello',
        rev: 1,
      );

      await db.clearAllUserTables();

      expect(await courseLocal.getCourse('c-1'), isNull);
      expect(await db.getMeta('sync.cursor'), isNull);
      expect(await noteLocal.getNotes(), isEmpty);
    });
  });

  group('NoteLocalDataSource (real SQLite)', () {
    test('joins lesson and course titles and searches across body, lesson, and course', () async {
      await courseLocal.upsertCourses([sampleCourse(id: 'c-1', title: 'Algorithms')]);
      await courseLocal.upsertLessons([
        sampleLesson(id: 'l-1', courseId: 'c-1', title: 'Binary Search'),
      ]);
      await noteLocal.upsertLocal(
        id: 'n-1',
        lessonId: 'l-1',
        body: 'Divide and conquer complexity is O(log n)',
        atSeconds: 90,
        rev: 2,
      );

      final byBody = await noteLocal.getNotes(query: 'complexity');
      expect(byBody.length, 1);
      expect(byBody.first.lessonTitle, 'Binary Search');
      expect(byBody.first.courseTitle, 'Algorithms');
      expect(byBody.first.courseId, 'c-1');
      expect(byBody.first.isDirty, isTrue);

      final byLesson = await noteLocal.getNotes(query: 'Binary');
      expect(byLesson.length, 1);

      final byCourse = await noteLocal.getNotes(query: 'Algorithms');
      expect(byCourse.length, 1);

      final byWildcard = await noteLocal.getNotes(query: '%');
      expect(byWildcard, isEmpty);

      await noteLocal.deleteLocal('n-1');
      expect(await noteLocal.getNote('n-1'), isNull);
    });
  });
}
