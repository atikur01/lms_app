import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/debouncer.dart';
import '../../../core/widgets/state_views.dart';
import 'course_controllers.dart';
import 'widgets/course_card.dart';
import 'widgets/course_filter_sheet.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _searchController = TextEditingController();
  final _debouncer = Debouncer();

  @override
  void dispose() {
    _searchController.dispose();
    _debouncer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(courseFilterProvider);
    final coursesAsync = ref.watch(exploreCoursesProvider);
    final categories = ref.watch(courseCategoriesProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Courses'),
        actions: [
          IconButton(
            tooltip: 'Filter and sort',
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: false,
                builder: (_) => CourseFilterSheet(categories: categories),
              );
            },
            icon: Badge(
              isLabelVisible: filter.hasActiveFilters,
              child: const Icon(Icons.tune_rounded),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                _debouncer.run(() {
                  ref.read(courseFilterProvider.notifier).setQuery(value);
                });
              },
              decoration: InputDecoration(
                hintText: 'Search courses, topics, or instructors...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: filter.query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 19),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(courseFilterProvider.notifier).setQuery('');
                        },
                      )
                    : null,
              ),
            ),
          ),
          if (categories.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: filter.category == null,
                      onSelected: (_) => ref
                          .read(courseFilterProvider.notifier)
                          .setCategory(null),
                    ),
                  ),
                  for (final cat in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(cat),
                        selected: filter.category == cat,
                        onSelected: (_) => ref
                            .read(courseFilterProvider.notifier)
                            .setCategory(cat),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: coursesAsync.when(
              loading: () => ListView(
                padding: AppSpacing.pagePadding,
                children: const [
                  SkeletonBox(height: 230),
                  SizedBox(height: 12),
                  SkeletonBox(height: 230),
                ],
              ),
              error: (err, _) => ErrorStateView(
                isOffline: err is AppException && err.isOfflineOrNetwork,
                message: err is AppException
                    ? err.userFriendlyMessage
                    : 'Unable to load courses.',
                onRetry: () => ref.invalidate(exploreCoursesProvider),
              ),
              data: (courses) {
                if (courses.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: 'No matching courses',
                    subtitle: filter.hasActiveFilters || filter.query.isNotEmpty
                        ? 'Try clearing your search or filters to see more courses.'
                        : 'Connect online to sync the course catalog.',
                    actionLabel: filter.hasActiveFilters
                        ? 'Reset Filters'
                        : 'Refresh',
                    onAction: () {
                      if (filter.hasActiveFilters) {
                        _searchController.clear();
                        ref.read(courseFilterProvider.notifier).reset();
                      } else {
                        ref.read(syncEngineProvider).syncNow();
                      }
                    },
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    await ref.read(syncEngineProvider).syncNow();
                    await ref
                        .read(courseRepositoryProvider)
                        .getCourses(filter, forceRefresh: true);
                    ref.invalidate(exploreCoursesProvider);
                  },
                  child: ListView.separated(
                    padding: AppSpacing.pagePadding,
                    itemCount: courses.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (_, index) =>
                        CourseCard(course: courses[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
