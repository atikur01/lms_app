import '../../../core/network/connectivity_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../domain/course_repository.dart';
import 'course_local_data_source.dart';
import 'course_models.dart';
import 'course_remote_data_source.dart';

class CourseRepositoryImpl implements CourseRepository {
  CourseRepositoryImpl({
    required this._local,
    required this._remote,
    required this._syncEngine,
    required this._connectivity,
  });

  final CourseLocalDataSource _local;
  final CourseRemoteDataSource _remote;
  final SyncEngine _syncEngine;
  final ConnectivityService _connectivity;

  @override
  Future<List<CourseModel>> getCourses(
    CourseFilter filter, {
    bool forceRefresh = false,
  }) async {
    final cached = await _local.getCourses(filter);
    if ((forceRefresh || cached.isEmpty) && _connectivity.isOnline) {
      try {
        final remote = await _remote.getCourses(filter: filter, limit: 50);
        await _local.upsertCourses(remote.items);
        return await _local.getCourses(filter);
      } catch (_) {
        if (cached.isNotEmpty) return cached;
        rethrow;
      }
    }
    return cached;
  }

  @override
  Future<List<String>> getCategories() => _local.getCategories();

  @override
  Future<CourseModel?> getCourseDetail(
    String courseId, {
    bool refresh = true,
  }) async {
    if (refresh && _connectivity.isOnline) {
      try {
        final remoteCourse = await _remote.getCourse(courseId);
        await _local.upsertCourses([remoteCourse]);
      } catch (_) {}
    }
    return _local.getCourse(courseId);
  }

  @override
  Future<List<LessonModel>> getLessons(
    String courseId, {
    bool refresh = true,
  }) async {
    if (refresh && _connectivity.isOnline) {
      try {
        final remoteLessons = await _remote.getLessons(courseId);
        await _local.upsertLessons(remoteLessons);
      } catch (_) {}
    }
    return _local.getLessons(courseId);
  }

  @override
  Future<LessonModel?> getLesson(String lessonId) => _local.getLesson(lessonId);

  @override
  Future<List<EnrolledCourseSummary>> getMyCourses() {
    return _local.getEnrolledCourseSummaries();
  }

  @override
  Future<List<CourseModel>> getBookmarkedCourses() {
    return _local.getBookmarkedCourses();
  }

  @override
  Future<Map<String, ProgressModel>> getCourseProgress(String courseId) {
    return _local.getCourseProgressMap(courseId);
  }

  @override
  Future<ProgressModel?> getLessonProgress(String lessonId) {
    return _local.getLessonProgress(lessonId);
  }

  @override
  Future<void> toggleBookmark(String courseId, bool nextBookmarked) async {
    await _local.setBookmarkLocal(courseId, nextBookmarked);
    await _syncEngine.enqueueMutation(
      type: nextBookmarked ? 'bookmark.upsert' : 'bookmark.delete',
      entityId: courseId,
      payload: {'courseId': courseId},
    );
  }

  @override
  Future<void> enrollFreeCourse(String courseId) async {
    await _local.setEnrollmentLocal(courseId, true);
    await _syncEngine.enqueueMutation(
      type: 'enrollment.upsert',
      entityId: courseId,
      payload: {'courseId': courseId},
    );
  }

  @override
  Future<void> unenrollCourse(String courseId) async {
    await _local.setEnrollmentLocal(courseId, false);
    await _syncEngine.enqueueMutation(
      type: 'enrollment.delete',
      entityId: courseId,
      payload: {'courseId': courseId},
    );
  }

  @override
  Future<void> saveProgress({
    required String lessonId,
    required int positionSeconds,
    bool? completed,
    bool triggerSync = true,
  }) async {
    final saved = await _local.upsertProgressLocal(
      lessonId: lessonId,
      positionSeconds: positionSeconds,
      completed: completed,
    );
    await _syncEngine.enqueueMutation(
      type: 'progress.upsert',
      entityId: lessonId,
      payload: {
        'lessonId': lessonId,
        'positionSeconds': saved.positionSeconds,
        'completed': ?completed,
        'clientUpdatedAt': saved.clientUpdatedAt.toIso8601String(),
      },
      triggerSync: triggerSync,
    );
  }

  @override
  Future<List<ReviewModel>> getReviews(String courseId) async {
    final data = await _remote.getReviews(courseId);
    return data.items;
  }

  @override
  Future<ReviewModel> submitReview({
    required String courseId,
    required int rating,
    required String comment,
  }) {
    return _remote.submitReview(
      courseId: courseId,
      rating: rating,
      comment: comment,
    );
  }

  @override
  Future<void> deleteReview(String reviewId) => _remote.deleteReview(reviewId);
}
