import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/course_thumbnail.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../data/course_models.dart';
import '../course_controllers.dart';

class CourseCard extends ConsumerWidget {
  const CourseCard({
    super.key,
    required this.course,
    this.progressPercent,
    this.compact = false,
  });

  final CourseModel course;
  final int? progressPercent;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/courses/${course.id}'),
        child: compact
            ? SizedBox(
                width: 248,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _thumbnailStack(height: 120, context: context, ref: ref),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: _details(context, compact: true),
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _thumbnailStack(height: 148, context: context, ref: ref),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: _details(context, compact: false),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _thumbnailStack({
    required double height,
    required BuildContext context,
    required WidgetRef ref,
  }) {
    return Stack(
      children: [
        CourseThumbnail(
          url: course.thumbnailUrl,
          category: course.category,
          height: height,
          width: double.infinity,
        ),
        Positioned(
          top: 10,
          left: 10,
          child: StatusBadge(
            label: course.category,
            backgroundColor: Colors.black.withValues(alpha: 0.62),
            textColor: Colors.white,
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Material(
            color: Colors.black.withValues(alpha: 0.5),
            shape: const CircleBorder(),
            child: IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: course.isBookmarked
                  ? 'Remove from wishlist'
                  : 'Save to wishlist',
              icon: Icon(
                course.isBookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: Colors.white,
                size: 19,
              ),
              onPressed: () async {
                await ref
                    .read(courseRepositoryProvider)
                    .toggleBookmark(course.id, !course.isBookmarked);
                ref.invalidate(exploreCoursesProvider);
                ref.invalidate(bookmarkedCoursesProvider);
                ref.invalidate(myCoursesProvider);
                ref.invalidate(courseDetailProvider(course.id));
              },
            ),
          ),
        ),
        if (course.isEnrolled)
          Positioned(
            bottom: 10,
            left: 10,
            child: const StatusBadge(
              label: 'Enrolled',
              backgroundColor: AppColors.success,
              textColor: Colors.white,
              icon: Icons.check_circle_rounded,
            ),
          ),
      ],
    );
  }

  Widget _details(BuildContext context, {required bool compact}) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          course.title,
          maxLines: compact ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: compact
              ? theme.textTheme.titleSmall
              : theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          course.instructorName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '${course.lessonCount} lessons',
                style: theme.textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.signal_cellular_alt_rounded,
              size: 14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                Formatters.levelLabel(course.level),
                style: theme.textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (course.ratingAverage != null && course.ratingCount > 0) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.star_rounded,
                size: 15,
                color: Color(0xFFF59E0B),
              ),
              const SizedBox(width: 2),
              Text(
                course.ratingAverage!.toStringAsFixed(1),
                style: theme.textTheme.labelMedium,
              ),
            ],
          ],
        ),
        if (progressPercent != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (progressPercent! / 100).clamp(0, 1),
                    minHeight: 6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$progressPercent%',
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                Formatters.price(course.price),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: course.isFree
                      ? AppColors.success
                      : theme.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (!compact)
                Text(
                  course.isEnrolled ? 'Continue →' : 'View details →',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
