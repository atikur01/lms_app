import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/course_thumbnail.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../../assessments/presentation/course_assessments_tab.dart';
import '../../certificates/data/certificate_repository.dart';
import '../../payments/data/payment_repository.dart';
import '../../player/presentation/playback_controller.dart';
import '../data/course_models.dart';
import 'course_controllers.dart';

class CourseDetailScreen extends ConsumerStatefulWidget {
  const CourseDetailScreen({super.key, required this.courseId});

  final String courseId;

  @override
  ConsumerState<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends ConsumerState<CourseDetailScreen> {
  bool _isEnrolling = false;

  Future<void> _handleEnrollOrCheckout(CourseModel course) async {
    setState(() => _isEnrolling = true);
    try {
      if (course.isFree) {
        await ref.read(courseRepositoryProvider).enrollFreeCourse(course.id);
        ref.invalidate(courseDetailProvider(course.id));
        ref.invalidate(courseLessonsProvider(course.id));
        ref.invalidate(myCoursesProvider);
        ref.invalidate(exploreCoursesProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Enrolled! All lessons are now unlocked.'),
            ),
          );
        }
      } else {
        if (!ref.read(connectivityServiceProvider).isOnline) {
          throw const AppException(
            code: 'OFFLINE',
            message: 'Connect to the internet to complete course checkout.',
          );
        }
        final checkout = await ref
            .read(paymentRepositoryProvider)
            .startCheckout(course.id);
        if (!mounted) return;
        final paid = await context.push<bool>(
          '/checkout',
          extra: {
            'orderId': checkout.order.id,
            'paymentUrl': checkout.paymentUrl,
            'courseTitle': course.title,
          },
        );
        if (paid == true) {
          await ref.read(syncEngineProvider).syncNow();
          ref.invalidate(courseDetailProvider(course.id));
          ref.invalidate(courseLessonsProvider(course.id));
          ref.invalidate(myCoursesProvider);
          ref.invalidate(exploreCoursesProvider);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Payment confirmed! Welcome to the course.'),
              ),
            );
          }
        }
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.userFriendlyMessage)),
        );
      }
    } finally {
      if (mounted) setState(() => _isEnrolling = false);
    }
  }

  Future<void> _claimCertificate(CourseModel course) async {
    try {
      final cert = await ref
          .read(certificateRepositoryProvider)
          .requestCertificate(course.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Certificate ready: ${cert.serial}')),
        );
        context.push('/certificates');
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.userFriendlyMessage)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final courseAsync = ref.watch(courseDetailProvider(widget.courseId));
    final lessonsAsync = ref.watch(courseLessonsProvider(widget.courseId));
    final progressMap =
        ref.watch(courseProgressMapProvider(widget.courseId)).value ?? const {};

    return courseAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorStateView(
          isOffline: err is AppException && err.isOfflineOrNetwork,
          message: err is AppException
              ? err.userFriendlyMessage
              : 'Could not load course details.',
          onRetry: () => ref.invalidate(courseDetailProvider(widget.courseId)),
        ),
      ),
      data: (course) {
        if (course == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyStateView(
              icon: Icons.school_outlined,
              title: 'Course unavailable',
              subtitle:
                  'This course could not be found in your offline cache.',
            ),
          );
        }

        final lessons = lessonsAsync.value ?? const <LessonModel>[];
        final completedCount = lessons
            .where((l) => progressMap[l.id]?.isCompleted == true)
            .length;
        final percent = lessons.isEmpty
            ? 0
            : ((completedCount * 100) / lessons.length).round();

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            body: NestedScrollView(
              headerSliverBuilder: (context, innerScrolled) => [
                SliverAppBar(
                  expandedHeight: 200,
                  pinned: true,
                  actions: [
                    IconButton(
                      tooltip: 'Course chat',
                      icon: const Icon(Icons.forum_outlined),
                      onPressed: () {
                        if (!course.isEnrolled) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Enroll to join the course chat.'),
                            ),
                          );
                          return;
                        }
                        context.push('/courses/${course.id}/chat');
                      },
                    ),
                    IconButton(
                      tooltip: course.isBookmarked
                          ? 'Remove bookmark'
                          : 'Bookmark course',
                      icon: Icon(
                        course.isBookmarked
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                      ),
                      onPressed: () async {
                        await ref
                            .read(courseRepositoryProvider)
                            .toggleBookmark(course.id, !course.isBookmarked);
                        ref.invalidate(courseDetailProvider(course.id));
                        ref.invalidate(bookmarkedCoursesProvider);
                        ref.invalidate(exploreCoursesProvider);
                      },
                    ),
                  ],
                  flexibleSpace: FlexibleSpaceBar(
                    background: Stack(
                      fit: StackFit.expand,
                      children: [
                        CourseThumbnail(
                          url: course.thumbnailUrl,
                          category: course.category,
                        ),
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.black.withValues(alpha: 0.35),
                                Colors.black.withValues(alpha: 0.7),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 16,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              StatusBadge(
                                label:
                                    '${course.category} • ${Formatters.levelLabel(course.level)}',
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.22,
                                ),
                                textColor: Colors.white,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                course.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'By ${course.instructorName}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.description,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            _MetaPill(
                              icon: Icons.menu_book_outlined,
                              label: '${lessons.isNotEmpty ? lessons.length : course.lessonCount} lessons',
                            ),
                            _MetaPill(
                              icon: Icons.people_outline_rounded,
                              label: '${course.studentCount} students',
                            ),
                            if (course.ratingAverage != null &&
                                course.ratingCount > 0)
                              _MetaPill(
                                icon: Icons.star_rounded,
                                label:
                                    '${course.ratingAverage!.toStringAsFixed(1)} (${course.ratingCount})',
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (course.isEnrolled) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Your Progress',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                    const Spacer(),
                                    Text(
                                      '$completedCount/${lessons.length} • $percent%',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelMedium,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: lessons.isEmpty
                                        ? 0
                                        : (completedCount / lessons.length),
                                    minHeight: 7,
                                  ),
                                ),
                                if (percent >= 100 && lessons.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  AppButton(
                                    label: 'Get Certificate',
                                    icon: Icons.workspace_premium_rounded,
                                    onPressed: () => _claimCertificate(course),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ] else ...[
                          AppButton(
                            label: course.isFree
                                ? 'Enroll for Free'
                                : 'Buy Course • ${Formatters.price(course.price)}',
                            icon: course.isFree
                                ? Icons.school_rounded
                                : Icons.lock_open_rounded,
                            isLoading: _isEnrolling,
                            onPressed: () => _handleEnrollOrCheckout(course),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabBarDelegate(
                    TabBar(
                      labelPadding: EdgeInsets.symmetric(horizontal: 6),
                      tabs: [
                        Tab(
                          child: Text(
                            'Lessons',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Tab(
                          child: Text(
                            'Assessments',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Tab(
                          child: Text(
                            'Reviews',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              body: TabBarView(
                children: [
                  _LessonsTab(
                    course: course,
                    lessonsAsync: lessonsAsync,
                    progressMap: progressMap,
                  ),
                  CourseAssessmentsTab(course: course),
                  _ReviewsTab(course: course),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LessonsTab extends ConsumerWidget {
  const _LessonsTab({
    required this.course,
    required this.lessonsAsync,
    required this.progressMap,
  });

  final CourseModel course;
  final AsyncValue<List<LessonModel>> lessonsAsync;
  final Map<String, ProgressModel> progressMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeDownloads = ref.watch(downloadProgressProvider);

    return lessonsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorStateView(
        message: 'Could not load lessons.',
        onRetry: () => ref.invalidate(courseLessonsProvider(course.id)),
      ),
      data: (lessons) {
        if (lessons.isEmpty) {
          return const EmptyStateView(
            icon: Icons.video_library_outlined,
            title: 'No lessons yet',
            subtitle: 'The instructor has not published lessons here yet.',
          );
        }
        return ListView.separated(
          padding: AppSpacing.pagePadding,
          itemCount: lessons.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final lesson = lessons[index];
            final progress = progressMap[lesson.id];
            final isDone = progress?.isCompleted == true;
            final download =
                ref.watch(lessonDownloadProvider(lesson.id)).value;
            final dlProgress = activeDownloads[lesson.id];
            final locked = !course.isEnrolled && !lesson.isPreview;

            return Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                leading: CircleAvatar(
                  backgroundColor: isDone
                      ? AppColors.successSoft
                      : locked
                      ? Theme.of(context).colorScheme.surfaceContainerHighest
                      : AppColors.primarySoft,
                  child: Icon(
                    isDone
                        ? Icons.check_rounded
                        : locked
                        ? Icons.lock_outline_rounded
                        : _iconForType(lesson.type),
                    size: 20,
                    color: isDone
                        ? AppColors.success
                        : locked
                        ? Theme.of(context).colorScheme.onSurfaceVariant
                        : AppColors.primary,
                  ),
                ),
                title: Text(
                  lesson.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        lesson.type.toUpperCase(),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      if (lesson.durationSeconds != null)
                        Text(
                          Formatters.duration(lesson.durationSeconds),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      if (lesson.isPreview && !course.isEnrolled)
                        const StatusBadge(
                          label: 'Preview',
                          backgroundColor: AppColors.secondarySoft,
                          textColor: AppColors.secondary,
                        ),
                      if (download != null)
                        const StatusBadge(
                          label: 'Offline',
                          backgroundColor: AppColors.successSoft,
                          textColor: AppColors.success,
                          icon: Icons.offline_pin_rounded,
                        ),
                    ],
                  ),
                ),
                trailing: (!locked && lesson.isPlayableMedia)
                    ? dlProgress != null
                          ? SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                value: dlProgress,
                                strokeWidth: 2.5,
                              ),
                            )
                          : IconButton(
                              tooltip: download != null
                                  ? 'Saved offline'
                                  : 'Download for offline study',
                              icon: Icon(
                                download != null
                                    ? Icons.download_done_rounded
                                    : Icons.download_for_offline_outlined,
                                color: download != null
                                    ? AppColors.success
                                    : Theme.of(context).colorScheme.primary,
                              ),
                              onPressed: download != null
                                  ? null
                                  : () async {
                                      try {
                                        await ref
                                            .read(
                                              downloadProgressProvider.notifier,
                                            )
                                            .startDownload(lesson);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Saved "${lesson.title}" offline',
                                                  ),
                                                ),
                                              );
                                        }
                                      } on AppException catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    e.userFriendlyMessage,
                                                  ),
                                                ),
                                              );
                                        }
                                      }
                                    },
                            )
                    : null,
                onTap: () {
                  if (locked) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Enroll in this course to open this lesson.'),
                      ),
                    );
                    return;
                  }
                  context.push('/courses/${course.id}/lessons/${lesson.id}');
                },
              ),
            );
          },
        );
      },
    );
  }

  IconData _iconForType(String type) {
    return switch (type) {
      'video' => Icons.play_arrow_rounded,
      'audio' => Icons.headphones_rounded,
      'pdf' => Icons.picture_as_pdf_outlined,
      _ => Icons.article_outlined,
    };
  }
}

class _ReviewsTab extends ConsumerWidget {
  const _ReviewsTab({required this.course});

  final CourseModel course;

  Future<void> _openReviewDialog(BuildContext context, WidgetRef ref) async {
    var rating = 5;
    final commentCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Write a review'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (i) => IconButton(
                    icon: Icon(
                      i < rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: const Color(0xFFF59E0B),
                      size: 30,
                    ),
                    onPressed: () => setState(() => rating = i + 1),
                  ),
                ),
              ),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Share how this course helped you...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (submitted == true) {
      try {
        await ref
            .read(courseRepositoryProvider)
            .submitReview(
              courseId: course.id,
              rating: rating,
              comment: commentCtrl.text,
            );
        ref.invalidate(courseReviewsProvider(course.id));
        ref.invalidate(courseDetailProvider(course.id));
      } on AppException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.userFriendlyMessage)),
          );
        }
      }
    }
    commentCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    if (!isOnline) {
      return OfflineFeatureCard(
        featureName: 'Course reviews',
        onRetry: () => ref.invalidate(courseReviewsProvider(course.id)),
      );
    }

    final reviewsAsync = ref.watch(courseReviewsProvider(course.id));
    return reviewsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorStateView(
        message: err is AppException
            ? err.userFriendlyMessage
            : 'Unable to load reviews.',
        onRetry: () => ref.invalidate(courseReviewsProvider(course.id)),
      ),
      data: (reviews) {
        return ListView(
          padding: AppSpacing.pagePadding,
          children: [
            if (course.isEnrolled) ...[
              AppButton(
                label: 'Write or Update My Review',
                icon: Icons.rate_review_outlined,
                outlined: true,
                onPressed: () => _openReviewDialog(context, ref),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            if (reviews.isEmpty)
              const EmptyStateView(
                icon: Icons.star_outline_rounded,
                title: 'No reviews yet',
                subtitle: 'Be the first student to share feedback.',
              )
            else
              for (final review in reviews) ...[
                Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                review.userName,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            Row(
                              children: List.generate(
                                5,
                                (i) => Icon(
                                  i < review.rating
                                      ? Icons.star_rounded
                                      : Icons.star_border_rounded,
                                  size: 16,
                                  color: const Color(0xFFF59E0B),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (review.comment.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            review.comment,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          Formatters.relativeTime(review.updatedAt),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: scheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  const _TabBarDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _TabBarDelegate oldDelegate) => false;
}
