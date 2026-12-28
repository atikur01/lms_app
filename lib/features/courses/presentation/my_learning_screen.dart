import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/state_views.dart';
import 'course_controllers.dart';
import 'widgets/course_card.dart';

class MyLearningScreen extends ConsumerWidget {
  const MyLearningScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myCoursesAsync = ref.watch(myCoursesProvider);
    final bookmarksAsync = ref.watch(bookmarkedCoursesProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My Learning'),
          actions: [
            IconButton(
              tooltip: 'Offline downloads',
              icon: const Icon(Icons.download_done_rounded),
              onPressed: () => context.push('/downloads'),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'In Progress'),
              Tab(text: 'Completed'),
              Tab(text: 'Wishlist'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            myCoursesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => ErrorStateView(
                message: 'Could not read your saved enrollments.',
                onRetry: () => ref.invalidate(myCoursesProvider),
              ),
              data: (all) {
                final active = all.where((e) => !e.isCompleted).toList();
                if (active.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.school_outlined,
                    title: 'No courses in progress',
                    subtitle:
                        'Enroll in a course from Explore to start learning and tracking progress offline.',
                    actionLabel: 'Browse Courses',
                    onAction: () => context.go('/explore'),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => ref.read(syncEngineProvider).syncNow(),
                  child: ListView.separated(
                    padding: AppSpacing.pagePadding,
                    itemCount: active.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (_, index) {
                      final item = active[index];
                      return CourseCard(
                        course: item.course,
                        progressPercent: item.percent,
                      );
                    },
                  ),
                );
              },
            ),
            myCoursesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => ErrorStateView(
                message: 'Could not load completed courses.',
                onRetry: () => ref.invalidate(myCoursesProvider),
              ),
              data: (all) {
                final completed = all.where((e) => e.isCompleted).toList();
                if (completed.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.workspace_premium_outlined,
                    title: 'No completed courses yet',
                    subtitle:
                        'Finish every lesson in a course to unlock your verified certificate.',
                  );
                }
                return ListView.separated(
                  padding: AppSpacing.pagePadding,
                  itemCount: completed.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (_, index) {
                    final item = completed[index];
                    return CourseCard(
                      course: item.course,
                      progressPercent: item.percent,
                    );
                  },
                );
              },
            ),
            bookmarksAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => ErrorStateView(
                message: 'Could not load your wishlist.',
                onRetry: () => ref.invalidate(bookmarkedCoursesProvider),
              ),
              data: (courses) {
                if (courses.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.bookmark_border_rounded,
                    title: 'Your wishlist is empty',
                    subtitle:
                        'Bookmark courses while browsing to save them for later — works offline too.',
                    actionLabel: 'Explore Courses',
                    onAction: () => context.go('/explore'),
                  );
                }
                return ListView.separated(
                  padding: AppSpacing.pagePadding,
                  itemCount: courses.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (_, index) => CourseCard(course: courses[index]),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
