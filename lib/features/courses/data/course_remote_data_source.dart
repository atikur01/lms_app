import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import 'course_models.dart';

class CourseRemoteDataSource {
  CourseRemoteDataSource(this._api);

  final ApiClient _api;

  Future<PaginatedData<CourseModel>> getCourses({
    required CourseFilter filter,
    int page = 1,
    int limit = AppConfig.defaultPageLimit,
  }) {
    return _api.getPaginated(
      '/courses',
      queryParameters: {
        'page': page,
        'limit': limit,
        'status': 'published',
        if (filter.query.trim().isNotEmpty) 'q': filter.query.trim(),
        if (filter.category != null && filter.category!.isNotEmpty)
          'category': filter.category,
        if (filter.level != null && filter.level!.isNotEmpty)
          'level': filter.level,
        'sort': filter.sort,
      },
      fromJson: CourseModel.fromJson,
    );
  }

  Future<CourseModel> getCourse(String id) {
    return _api.getData(
      '/courses/$id',
      parser: (data) =>
          CourseModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<List<LessonModel>> getLessons(String courseId) {
    return _api.getData(
      '/courses/$courseId/lessons',
      parser: (data) => (data as List)
          .whereType<Map>()
          .map((e) => LessonModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Future<PaginatedData<CourseModel>> getMyCourses({int page = 1}) {
    return _api.getPaginated(
      '/me/courses',
      queryParameters: {'page': page, 'limit': 50},
      fromJson: (json) {
        final courseMap = json['course'] is Map
            ? Map<String, dynamic>.from(json['course'] as Map)
            : json;
        return CourseModel.fromJson(courseMap);
      },
    );
  }

  Future<void> enroll(String courseId) {
    return _api.postData<void>(
      '/courses/$courseId/enroll',
      parser: (_) {},
    );
  }

  Future<void> unenroll(String courseId) {
    return _api.delete('/courses/$courseId/enroll');
  }

  Future<void> bookmark(String courseId) {
    return _api.putData<void>(
      '/courses/$courseId/bookmark',
      parser: (_) {},
    );
  }

  Future<void> removeBookmark(String courseId) {
    return _api.delete('/courses/$courseId/bookmark');
  }

  Future<PaginatedData<ReviewModel>> getReviews(String courseId, {int page = 1}) {
    return _api.getPaginated(
      '/courses/$courseId/reviews',
      queryParameters: {'page': page, 'limit': 20},
      fromJson: ReviewModel.fromJson,
    );
  }

  Future<ReviewModel> submitReview({
    required String courseId,
    required int rating,
    required String comment,
  }) {
    return _api.putData(
      '/courses/$courseId/review',
      body: {'rating': rating, 'comment': comment.trim()},
      parser: (data) =>
          ReviewModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<void> deleteReview(String reviewId) {
    return _api.delete('/reviews/$reviewId');
  }
}
