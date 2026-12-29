import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/sync/sync_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/note_model.dart';
import 'notes_controller.dart';
import 'widgets/note_editor_sheet.dart';

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showConflictDialog(SyncConflict conflict) async {
    final serverBody = conflict.serverRecord?['body']?.toString() ?? '(deleted)';
    final localBody = conflict.localPayload['body']?.toString() ?? '';

    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Resolve note conflict'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(conflict.message, style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 12),
              Text('Your offline draft', style: Theme.of(ctx).textTheme.labelLarge),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warningSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(localBody, style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 12),
              Text('Server version', style: Theme.of(ctx).textTheme.labelLarge),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.infoSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(serverBody, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'server'),
            child: const Text('Keep Server'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'local'),
            child: const Text('Keep My Draft'),
          ),
        ],
      ),
    );

    final engine = ref.read(syncEngineProvider);
    if (choice == 'server') {
      await engine.resolveConflictKeepServer(conflict.id);
    } else if (choice == 'local') {
      await engine.resolveConflictKeepLocal(conflict);
    }
    ref.invalidate(syncConflictsProvider);
    ref.invalidate(allNotesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final notesAsync = ref.watch(allNotesProvider);
    final conflicts = ref.watch(syncConflictsProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study Notes'),
        actions: [
          IconButton(
            tooltip: 'Sync notes now',
            icon: const Icon(Icons.sync_rounded),
            onPressed: () => ref.read(syncEngineProvider).syncNow(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) =>
                  ref.read(noteSearchQueryProvider.notifier).setQuery(v),
              decoration: InputDecoration(
                hintText: 'Search notes, lessons, or courses...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 19),
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(noteSearchQueryProvider.notifier)
                              .setQuery('');
                        },
                      )
                    : null,
              ),
            ),
          ),
          if (conflicts.isNotEmpty)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.sync_problem_rounded,
                    color: AppColors.danger,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${conflicts.length} note conflict${conflicts.length == 1 ? '' : 's'} ready to resolve.',
                      style: const TextStyle(
                        color: Color(0xFF991B1B),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showConflictDialog(conflicts.first),
                    child: const Text('Review'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: notesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => ErrorStateView(
                message: 'Could not read your offline notes.',
                onRetry: () => ref.invalidate(allNotesProvider),
              ),
              data: (notes) {
                if (notes.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.edit_note_rounded,
                    title: 'No notes yet',
                    subtitle:
                        'Open any lesson to take timestamped notes. They are stored locally and sync automatically.',
                  );
                }
                return ListView.separated(
                  padding: AppSpacing.pagePadding,
                  itemCount: notes.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (_, index) => _NoteCard(note: notes[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteCard extends ConsumerWidget {
  const _NoteCard({required this.note});

  final NoteModel note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        onTap: () {
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) =>
                NoteEditorSheet(lessonId: note.lessonId, existing: note),
          );
        },
        child: Padding(
          padding: AppSpacing.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      note.courseTitle ?? 'Course Lesson',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  if (note.isDirty)
                    const StatusBadge(
                      label: 'Pending sync',
                      backgroundColor: AppColors.warningSoft,
                      textColor: Color(0xFF92400E),
                      icon: Icons.schedule_rounded,
                    )
                  else
                    const StatusBadge(
                      label: 'Synced',
                      backgroundColor: AppColors.successSoft,
                      textColor: AppColors.success,
                    ),
                ],
              ),
              if (note.lessonTitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  note.lessonTitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
              const SizedBox(height: 8),
              Text(
                note.body,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (note.atSeconds != null) ...[
                    StatusBadge(
                      label: Formatters.timestamp(note.atSeconds),
                      backgroundColor: AppColors.primarySoft,
                      textColor: AppColors.primary,
                      icon: Icons.play_arrow_rounded,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    Formatters.relativeTime(note.updatedAt),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const Spacer(),
                  if (note.courseId != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Open lesson',
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      onPressed: () {
                        context.push(
                          '/courses/${note.courseId}/lessons/${note.lessonId}',
                        );
                      },
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Delete note',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    onPressed: () async {
                      await ref.read(noteRepositoryProvider).deleteNote(note);
                      ref.invalidate(allNotesProvider);
                      ref.invalidate(lessonNotesProvider(note.lessonId));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
