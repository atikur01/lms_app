import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../../courses/data/course_models.dart';
import 'assessment_controllers.dart';

class CourseAssessmentsTab extends ConsumerWidget {
  const CourseAssessmentsTab({super.key, required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!course.isEnrolled) {
      return const EmptyStateView(
        icon: Icons.lock_outline_rounded,
        title: 'Enroll to unlock assessments',
        subtitle: 'Quizzes and assignments become available after enrolling.',
      );
    }

    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    if (!isOnline) {
      return OfflineFeatureCard(
        featureName: 'Quizzes and assignments',
        onRetry: () {
          ref.invalidate(courseQuizzesProvider(course.id));
          ref.invalidate(courseAssignmentsProvider(course.id));
        },
      );
    }

    final quizzesAsync = ref.watch(courseQuizzesProvider(course.id));
    final assignmentsAsync = ref.watch(courseAssignmentsProvider(course.id));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(courseQuizzesProvider(course.id));
        ref.invalidate(courseAssignmentsProvider(course.id));
      },
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          Text('Quizzes', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          quizzesAsync.when(
            loading: () => const SkeletonBox(height: 88),
            error: (err, _) => ErrorStateView(
              message: err is AppException
                  ? err.userFriendlyMessage
                  : 'Could not load quizzes.',
              onRetry: () => ref.invalidate(courseQuizzesProvider(course.id)),
            ),
            data: (quizzes) {
              if (quizzes.isEmpty) {
                return Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text(
                      'No quizzes in this course yet.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final quiz in quizzes) ...[
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(14),
                        leading: CircleAvatar(
                          backgroundColor: quiz.passed
                              ? AppColors.successSoft
                              : AppColors.primarySoft,
                          child: Icon(
                            quiz.passed
                                ? Icons.verified_rounded
                                : Icons.quiz_outlined,
                            color: quiz.passed
                                ? AppColors.success
                                : AppColors.primary,
                          ),
                        ),
                        title: Text(
                          quiz.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              StatusBadge(
                                label: '${quiz.questionCount} questions',
                                backgroundColor: Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerHighest,
                                textColor: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                              if (quiz.timeLimitSeconds != null)
                                StatusBadge(
                                  label: Formatters.duration(
                                    quiz.timeLimitSeconds,
                                  ),
                                  backgroundColor: AppColors.infoSoft,
                                  textColor: AppColors.primary,
                                  icon: Icons.timer_outlined,
                                ),
                              if (quiz.bestPercent != null)
                                StatusBadge(
                                  label: 'Best ${quiz.bestPercent}%',
                                  backgroundColor: quiz.passed
                                      ? AppColors.successSoft
                                      : AppColors.warningSoft,
                                  textColor: quiz.passed
                                      ? AppColors.success
                                      : const Color(0xFF92400E),
                                ),
                            ],
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(
                          '/quizzes/${quiz.id}',
                          extra: {
                            'title': quiz.title,
                            'courseId': course.id,
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Assignments', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          assignmentsAsync.when(
            loading: () => const SkeletonBox(height: 88),
            error: (err, _) => ErrorStateView(
              message: err is AppException
                  ? err.userFriendlyMessage
                  : 'Could not load assignments.',
              onRetry: () =>
                  ref.invalidate(courseAssignmentsProvider(course.id)),
            ),
            data: (assignments) {
              if (assignments.isEmpty) {
                return Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text(
                      'No assignments in this course yet.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final assignment in assignments) ...[
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(14),
                        leading: CircleAvatar(
                          backgroundColor: assignment.mySubmission?.isGraded ==
                                  true
                              ? AppColors.successSoft
                              : AppColors.secondarySoft,
                          child: Icon(
                            Icons.assignment_outlined,
                            color: assignment.mySubmission?.isGraded == true
                                ? AppColors.success
                                : AppColors.secondary,
                          ),
                        ),
                        title: Text(
                          assignment.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (assignment.dueAt != null)
                                StatusBadge(
                                  label:
                                      'Due ${Formatters.dateShort(assignment.dueAt)}',
                                  backgroundColor: assignment.isPastDue &&
                                          assignment.mySubmission == null
                                      ? AppColors.dangerSoft
                                      : AppColors.warningSoft,
                                  textColor: assignment.isPastDue &&
                                          assignment.mySubmission == null
                                      ? AppColors.danger
                                      : const Color(0xFF92400E),
                                ),
                              if (assignment.mySubmission?.isGraded == true)
                                StatusBadge(
                                  label:
                                      'Graded ${assignment.mySubmission!.score}/${assignment.maxScore}',
                                  backgroundColor: AppColors.successSoft,
                                  textColor: AppColors.success,
                                )
                              else if (assignment.mySubmission != null)
                                const StatusBadge(
                                  label: 'Submitted',
                                  backgroundColor: AppColors.infoSoft,
                                  textColor: AppColors.primary,
                                ),
                            ],
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(
                          '/assignments/${assignment.id}',
                          extra: course.id,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
