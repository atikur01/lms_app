import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/state_views.dart';
import 'course_controllers.dart';
import 'widgets/course_card.dart';

class BookmarksScreen extends ConsumerWidget {
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarksAsync = ref.watch(bookmarkedCoursesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Saved Wishlist')),
      body: bookmarksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => ErrorStateView(
          message: 'Could not load your saved courses.',
          onRetry: () => ref.invalidate(bookmarkedCoursesProvider),
        ),
        data: (courses) {
          if (courses.isEmpty) {
            return EmptyStateView(
              icon: Icons.bookmark_border_rounded,
              title: 'No saved courses yet',
              subtitle:
                  'Tap the bookmark icon on any course to access it quickly even offline.',
              actionLabel: 'Explore Courses',
              onAction: () => context.go('/explore'),
            );
          }
          return ListView.separated(
            padding: AppSpacing.pagePadding,
            itemCount: courses.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (_, i) => CourseCard(course: courses[i]),
          );
        },
      ),
    );
  }
}
