import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/sync_status_chip.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../courses/data/course_models.dart';
import '../../courses/presentation/course_controllers.dart';
import '../../courses/presentation/widgets/course_card.dart';
import '../../notifications/data/notification_repository.dart';
import '../../player/presentation/playback_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final myCoursesAsync = ref.watch(myCoursesProvider);
    final exploreAsync = ref.watch(exploreCoursesProvider);
    final downloadsAsync = ref.watch(allDownloadsProvider);
    final unreadCount = ref.watch(unreadNotificationCountProvider).value ?? 0;
    final sync = ref.watch(syncSnapshotProvider).value;

    final firstName = (user?.name.split(' ').first ?? 'Learner').trim();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hello, $firstName',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              sync?.lastSyncedAt != null
                  ? 'Last synced ${Formatters.relativeTime(sync!.lastSyncedAt)}'
                  : 'Ready to learn anywhere',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          SyncStatusChip(onTap: () => context.push('/sync-queue')),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(syncEngineProvider).syncNow();
          ref.invalidate(myCoursesProvider);
          ref.invalidate(exploreCoursesProvider);
          ref.invalidate(unreadNotificationCountProvider);
        },
        child: ListView(
          padding: AppSpacing.pagePadding,
          children: [
            myCoursesAsync.when(
              loading: () => const SkeletonBox(height: 156),
              error: (_, _) => const SizedBox.shrink(),
              data: (enrolled) {
                if (enrolled.isEmpty) {
                  return _WelcomeHeroCard(
                    onExplore: () => context.go('/explore'),
                  );
                }
                final active = enrolled.firstWhere(
                  (e) => !e.isCompleted,
                  orElse: () => enrolled.first,
                );
                return _ContinueLearningCard(summary: active);
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            _QuickStatsRow(
              enrolledCount: myCoursesAsync.value?.length ?? 0,
              completedCount:
                  myCoursesAsync.value?.where((e) => e.isCompleted).length ?? 0,
              downloadCount: downloadsAsync.value?.length ?? 0,
              pendingSyncCount: sync?.pendingCount ?? 0,
            ),
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: 'Quick Access',
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.download_done_rounded,
                    color: AppColors.secondary,
                    label: 'Offline Library',
                    onTap: () => context.push('/downloads'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.workspace_premium_outlined,
                    color: AppColors.primary,
                    label: 'Certificates',
                    onTap: () => context.push('/certificates'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.bookmark_outline_rounded,
                    color: AppColors.warning,
                    label: 'Wishlist',
                    onTap: () => context.push('/bookmarks'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxl),
            myCoursesAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (enrolled) {
                if (enrolled.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader(
                      title: 'My Courses',
                      actionLabel: 'See all',
                      onAction: () => context.go('/learning'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 242,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: enrolled.take(6).length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final item = enrolled[index];
                          return CourseCard(
                            course: item.course,
                            progressPercent: item.percent,
                            compact: true,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                  ],
                );
              },
            ),
            SectionHeader(
              title: 'Recommended Courses',
              actionLabel: 'Explore',
              onAction: () => context.go('/explore'),
            ),
            const SizedBox(height: AppSpacing.sm),
            exploreAsync.when(
              loading: () => Column(
                children: const [
                  SkeletonBox(height: 220),
                  SizedBox(height: 12),
                  SkeletonBox(height: 220),
                ],
              ),
              error: (err, _) => ErrorStateView(
                message: 'Could not load courses right now.',
                isOffline: !(sync?.isOnline ?? true),
                onRetry: () => ref.invalidate(exploreCoursesProvider),
              ),
              data: (courses) {
                if (courses.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.school_outlined,
                    title: 'No courses synced yet',
                    subtitle:
                        'Connect to the internet once to download your catalog for offline browsing.',
                    actionLabel: 'Sync Now',
                    onAction: () => ref.read(syncEngineProvider).syncNow(),
                  );
                }
                return Column(
                  children: [
                    for (final course in courses.take(4)) ...[
                      CourseCard(course: course),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeHeroCard extends StatelessWidget {
  const _WelcomeHeroCard({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary, AppColors.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              'OFFLINE-READY CAMPUS',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Learn without interruptions',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Enroll in courses, download lessons, and keep every note and timestamp synced automatically.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onExplore,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.primaryDark,
              minimumSize: const Size(160, 42),
            ),
            icon: const Icon(Icons.explore_rounded, size: 18),
            label: const Text('Explore Courses'),
          ),
        ],
      ),
    );
  }
}

class _ContinueLearningCard extends StatelessWidget {
  const _ContinueLearningCard({required this.summary});

  final EnrolledCourseSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.play_circle_fill_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 6),
              const Text(
                'CONTINUE LEARNING',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
              const Spacer(),
              Text(
                '${summary.percent}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            summary.course.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            summary.nextLesson != null
                ? 'Next: ${summary.nextLesson!.title}'
                : '${summary.completedLessons} of ${summary.totalLessons} lessons done',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (summary.percent / 100).clamp(0, 1),
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF5EEAD4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton.icon(
                onPressed: () {
                  final next = summary.nextLesson;
                  if (next != null) {
                    context.push(
                      '/courses/${summary.course.id}/lessons/${next.id}',
                    );
                  } else {
                    context.push('/courses/${summary.course.id}');
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primaryDark,
                  minimumSize: const Size(138, 40),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text('Resume'),
              ),
              const SizedBox(width: 10),
              TextButton(
                onPressed: () => context.push('/courses/${summary.course.id}'),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('Open course'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickStatsRow extends StatelessWidget {
  const _QuickStatsRow({
    required this.enrolledCount,
    required this.completedCount,
    required this.downloadCount,
    required this.pendingSyncCount,
  });

  final int enrolledCount;
  final int completedCount;
  final int downloadCount;
  final int pendingSyncCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            label: 'Enrolled',
            value: '$enrolledCount',
            icon: Icons.menu_book_rounded,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatCard(
            label: 'Done',
            value: '$completedCount',
            icon: Icons.check_circle_rounded,
            color: AppColors.success,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatCard(
            label: 'Offline',
            value: '$downloadCount',
            icon: Icons.download_done_rounded,
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatCard(
            label: 'Queued',
            value: '$pendingSyncCount',
            icon: Icons.cloud_upload_rounded,
            color: pendingSyncCount > 0 ? AppColors.warning : AppColors.success,
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(height: 4),
            Text(value, style: Theme.of(context).textTheme.titleMedium),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
