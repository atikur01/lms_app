import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../data/course_local_data_source.dart';
import '../data/course_models.dart';
import '../data/course_remote_data_source.dart';
import '../data/course_repository_impl.dart';
import '../domain/course_repository.dart';

final courseLocalDataSourceProvider = Provider<CourseLocalDataSource>((ref) {
  return CourseLocalDataSource(ref.watch(appDatabaseProvider));
});

final courseRemoteDataSourceProvider = Provider<CourseRemoteDataSource>((ref) {
  return CourseRemoteDataSource(ref.watch(apiClientProvider));
});

final courseRepositoryProvider = Provider<CourseRepository>((ref) {
  return CourseRepositoryImpl(
    local: ref.watch(courseLocalDataSourceProvider),
    remote: ref.watch(courseRemoteDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  );
});

class CourseFilterController extends Notifier<CourseFilter> {
  @override
  CourseFilter build() => const CourseFilter();

  void setQuery(String query) {
    state = state.copyWith(query: query);
  }

  void setCategory(String? category) {
    state = category == null || category.isEmpty
        ? state.copyWith(clearCategory: true)
        : state.copyWith(category: category);
  }

  void setLevel(String? level) {
    state = level == null || level.isEmpty
        ? state.copyWith(clearLevel: true)
        : state.copyWith(level: level);
  }

  void setSort(String sort) {
    state = state.copyWith(sort: sort);
  }

  void reset() {
    state = const CourseFilter();
  }
}

final courseFilterProvider =
    NotifierProvider<CourseFilterController, CourseFilter>(
      CourseFilterController.new,
    );

final exploreCoursesProvider = FutureProvider<List<CourseModel>>((ref) {
  ref.watch(syncDataChangedProvider);
  final filter = ref.watch(courseFilterProvider);
  return ref.watch(courseRepositoryProvider).getCourses(filter);
});

final courseCategoriesProvider = FutureProvider<List<String>>((ref) {
  ref.watch(syncDataChangedProvider);
  return ref.watch(courseRepositoryProvider).getCategories();
});

final myCoursesProvider = FutureProvider<List<EnrolledCourseSummary>>((ref) {
  ref.watch(syncDataChangedProvider);
  return ref.watch(courseRepositoryProvider).getMyCourses();
});

final bookmarkedCoursesProvider = FutureProvider<List<CourseModel>>((ref) {
  ref.watch(syncDataChangedProvider);
  return ref.watch(courseRepositoryProvider).getBookmarkedCourses();
});

final courseDetailProvider = FutureProvider.autoDispose
    .family<CourseModel?, String>((ref, courseId) {
      ref.watch(syncDataChangedProvider);
      return ref
          .watch(courseRepositoryProvider)
          .getCourseDetail(courseId, refresh: true);
    });

final courseLessonsProvider = FutureProvider.autoDispose
    .family<List<LessonModel>, String>((ref, courseId) {
      ref.watch(syncDataChangedProvider);
      return ref
          .watch(courseRepositoryProvider)
          .getLessons(courseId, refresh: true);
    });

final courseProgressMapProvider = FutureProvider.autoDispose
    .family<Map<String, ProgressModel>, String>((ref, courseId) {
      ref.watch(syncDataChangedProvider);
      return ref.watch(courseRepositoryProvider).getCourseProgress(courseId);
    });

final courseReviewsProvider = FutureProvider.autoDispose
    .family<List<ReviewModel>, String>((ref, courseId) {
      return ref.watch(courseRepositoryProvider).getReviews(courseId);
    });
