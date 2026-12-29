import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../data/assessment_models.dart';
import '../data/assessment_remote_data_source.dart';

final assessmentRemoteDataSourceProvider = Provider<AssessmentRemoteDataSource>(
  (ref) {
    return AssessmentRemoteDataSource(ref.watch(apiClientProvider));
  },
);

final courseQuizzesProvider = FutureProvider.autoDispose
    .family<List<QuizModel>, String>((ref, courseId) {
      return ref.watch(assessmentRemoteDataSourceProvider).getQuizzes(courseId);
    });

final courseAssignmentsProvider = FutureProvider.autoDispose
    .family<List<AssignmentModel>, String>((ref, courseId) {
      return ref
          .watch(assessmentRemoteDataSourceProvider)
          .getAssignments(courseId);
    });

final assignmentDetailProvider = FutureProvider.autoDispose
    .family<AssignmentModel, String>((ref, assignmentId) {
      return ref
          .watch(assessmentRemoteDataSourceProvider)
          .getAssignment(assignmentId);
    });
