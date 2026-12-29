import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import 'assessment_controllers.dart';

class AssignmentDetailScreen extends ConsumerStatefulWidget {
  const AssignmentDetailScreen({
    super.key,
    required this.assignmentId,
    this.courseId,
  });

  final String assignmentId;
  final String? courseId;

  @override
  ConsumerState<AssignmentDetailScreen> createState() =>
      _AssignmentDetailScreenState();
}

class _AssignmentDetailScreenState
    extends ConsumerState<AssignmentDetailScreen> {
  final _textController = TextEditingController();
  File? _selectedFile;
  bool _submitting = false;
  double _uploadProgress = 0;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path != null) {
      setState(() => _selectedFile = File(path));
    }
  }

  Future<void> _submit() async {
    if (_textController.text.trim().isEmpty && _selectedFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a response or attach a file before submitting.'),
        ),
      );
      return;
    }
    setState(() {
      _submitting = true;
      _uploadProgress = 0;
    });
    try {
      await ref
          .read(assessmentRemoteDataSourceProvider)
          .submitAssignment(
            assignmentId: widget.assignmentId,
            text: _textController.text,
            file: _selectedFile,
            onSendProgress: (sent, total) {
              if (total > 0 && mounted) {
                setState(() => _uploadProgress = sent / total);
              }
            },
          );
      _textController.clear();
      _selectedFile = null;
      ref.invalidate(assignmentDetailProvider(widget.assignmentId));
      if (widget.courseId != null) {
        ref.invalidate(courseAssignmentsProvider(widget.courseId!));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Assignment submitted successfully!')),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.userFriendlyMessage)),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final assignmentAsync = ref.watch(
      assignmentDetailProvider(widget.assignmentId),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Assignment')),
      body: assignmentAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          isOffline: err is AppException && err.isOfflineOrNetwork,
          message: err is AppException
              ? err.userFriendlyMessage
              : 'Could not load assignment.',
          onRetry: () =>
              ref.invalidate(assignmentDetailProvider(widget.assignmentId)),
        ),
        data: (assignment) {
          final sub = assignment.mySubmission;
          return ListView(
            padding: AppSpacing.pagePadding,
            children: [
              Text(
                assignment.title,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusBadge(
                    label: 'Max ${assignment.maxScore} pts',
                    backgroundColor: AppColors.primarySoft,
                    textColor: AppColors.primary,
                  ),
                  if (assignment.dueAt != null)
                    StatusBadge(
                      label: 'Due ${Formatters.dateTime(assignment.dueAt)}',
                      backgroundColor: assignment.isPastDue && sub == null
                          ? AppColors.dangerSoft
                          : AppColors.warningSoft,
                      textColor: assignment.isPastDue && sub == null
                          ? AppColors.danger
                          : const Color(0xFF92400E),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Card(
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Instructions',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        assignment.instructions,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ),
              if (sub != null) ...[
                const SizedBox(height: AppSpacing.lg),
                Card(
                  color: sub.isGraded
                      ? AppColors.successSoft.withValues(alpha: 0.45)
                      : AppColors.infoSoft.withValues(alpha: 0.45),
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              sub.isGraded
                                  ? 'Graded Submission'
                                  : 'Submitted Work',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const Spacer(),
                            if (sub.isLate)
                              const StatusBadge(
                                label: 'Late',
                                backgroundColor: AppColors.warningSoft,
                                textColor: Color(0xFF92400E),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Sent ${Formatters.dateTime(sub.submittedAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (sub.text != null && sub.text!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(sub.text!),
                        ],
                        if (sub.fileName != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.attach_file_rounded, size: 16),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '${sub.fileName!} (${Formatters.fileSize(sub.fileSizeBytes)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (sub.isGraded) ...[
                          const Divider(height: 20),
                          Text(
                            'Score: ${sub.score}/${assignment.maxScore}',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(color: AppColors.success),
                          ),
                          if (sub.feedback != null &&
                              sub.feedback!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text('Feedback: ${sub.feedback!}'),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              if (sub == null || !sub.isGraded) ...[
                const SizedBox(height: AppSpacing.xl),
                Text(
                  sub == null ? 'Submit Your Work' : 'Replace Submission',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _textController,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText: 'Write your answer or submission notes...',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _submitting ? null : _pickFile,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(
                    _selectedFile != null
                        ? _selectedFile!.path.split(Platform.pathSeparator).last
                        : 'Attach File (PDF, Image, DOC, ZIP)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_submitting && _uploadProgress > 0) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: _uploadProgress),
                ],
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: sub == null
                      ? 'Submit Assignment'
                      : 'Update Submission',
                  isLoading: _submitting,
                  onPressed: _submit,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
