import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/note_model.dart';
import '../notes_controller.dart';

class NoteEditorSheet extends ConsumerStatefulWidget {
  const NoteEditorSheet({
    super.key,
    required this.lessonId,
    this.existing,
    this.initialAtSeconds,
  });

  final String lessonId;
  final NoteModel? existing;
  final int? initialAtSeconds;

  @override
  ConsumerState<NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends ConsumerState<NoteEditorSheet> {
  late final TextEditingController _bodyController;
  int? _atSeconds;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _bodyController = TextEditingController(text: widget.existing?.body ?? '');
    _atSeconds = widget.existing?.atSeconds ?? widget.initialAtSeconds;
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _bodyController.text.trim();
    if (text.isEmpty) return;
    setState(() => _isSaving = true);
    try {
      final repo = ref.read(noteRepositoryProvider);
      if (widget.existing != null) {
        await repo.updateNote(
          existing: widget.existing!,
          body: text,
          atSeconds: _atSeconds,
        );
      } else {
        await repo.createNote(
          lessonId: widget.lessonId,
          body: text,
          atSeconds: _atSeconds,
        );
      }
      ref.invalidate(allNotesProvider);
      ref.invalidate(lessonNotesProvider(widget.lessonId));
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outline,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                widget.existing != null ? 'Edit Note' : 'Add Study Note',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              if (_atSeconds != null)
                InputChip(
                  avatar: const Icon(Icons.schedule_rounded, size: 15),
                  label: Text(Formatters.timestamp(_atSeconds)),
                  onDeleted: () => setState(() => _atSeconds = null),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bodyController,
            maxLines: 5,
            autofocus: true,
            decoration: const InputDecoration(
              hintText:
                  'Write a key takeaway, formula, or question (saved offline first)...',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.offline_pin_rounded,
                size: 16,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Saved immediately on device and synced when online.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: widget.existing != null ? 'Save Changes' : 'Save Note',
            isLoading: _isSaving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
