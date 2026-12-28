import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../course_controllers.dart';

class CourseFilterSheet extends ConsumerStatefulWidget {
  const CourseFilterSheet({super.key, required this.categories});

  final List<String> categories;

  @override
  ConsumerState<CourseFilterSheet> createState() => _CourseFilterSheetState();
}

class _CourseFilterSheetState extends ConsumerState<CourseFilterSheet> {
  String? _category;
  String? _level;
  String _sort = 'popular';

  @override
  void initState() {
    super.initState();
    final current = ref.read(courseFilterProvider);
    _category = current.category;
    _level = current.level;
    _sort = current.sort;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Filter & Sort', style: theme.textTheme.titleLarge),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _category = null;
                      _level = null;
                      _sort = 'popular';
                    });
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Sort by', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in const [
                  ('popular', 'Most Popular'),
                  ('newest', 'Newest'),
                  ('rating', 'Highest Rated'),
                  ('title', 'Title A–Z'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2),
                    selected: _sort == entry.$1,
                    onSelected: (_) => setState(() => _sort = entry.$1),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Level', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _level == null,
                  onSelected: (_) => setState(() => _level = null),
                ),
                for (final entry in const [
                  ('beginner', 'Beginner'),
                  ('intermediate', 'Intermediate'),
                  ('advanced', 'Advanced'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2),
                    selected: _level == entry.$1,
                    onSelected: (_) => setState(() => _level = entry.$1),
                  ),
              ],
            ),
            if (widget.categories.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Category', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _category == null,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                  for (final cat in widget.categories)
                    ChoiceChip(
                      label: Text(cat),
                      selected: _category == cat,
                      onSelected: (_) => setState(() => _category = cat),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: 'Apply Filters',
              onPressed: () {
                final ctrl = ref.read(courseFilterProvider.notifier);
                ctrl.setCategory(_category);
                ctrl.setLevel(_level);
                ctrl.setSort(_sort);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}
