import '../data/course_models.dart';

abstract interface class CourseRepository {
  Future<List<CourseModel>> getCourses(
    CourseFilter filter, {
    bool forceRefresh = false,
  });
  Future<List<String>> getCategories();
  Future<CourseModel?> getCourseDetail(String courseId, {bool refresh = true});
  Future<List<LessonModel>> getLessons(String courseId, {bool refresh = true});
  Future<LessonModel?> getLesson(String lessonId);
  Future<List<EnrolledCourseSummary>> getMyCourses();
  Future<List<CourseModel>> getBookmarkedCourses();
  Future<Map<String, ProgressModel>> getCourseProgress(String courseId);
  Future<ProgressModel?> getLessonProgress(String lessonId);
  Future<void> toggleBookmark(String courseId, bool nextBookmarked);
  Future<void> enrollFreeCourse(String courseId);
  Future<void> unenrollCourse(String courseId);
  Future<void> saveProgress({
    required String lessonId,
    required int positionSeconds,
    bool? completed,
    bool triggerSync = true,
  });
  Future<List<ReviewModel>> getReviews(String courseId);
  Future<ReviewModel> submitReview({
    required String courseId,
    required int rating,
    required String comment,
  });
  Future<void> deleteReview(String reviewId);
}
