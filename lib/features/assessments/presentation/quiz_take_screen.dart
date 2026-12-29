import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/assessment_models.dart';
import 'assessment_controllers.dart';

class QuizTakeScreen extends ConsumerStatefulWidget {
  const QuizTakeScreen({
    super.key,
    required this.quizId,
    required this.quizTitle,
    this.courseId,
  });

  final String quizId;
  final String quizTitle;
  final String? courseId;

  @override
  ConsumerState<QuizTakeScreen> createState() => _QuizTakeScreenState();
}

class _QuizTakeScreenState extends ConsumerState<QuizTakeScreen> {
  QuizAttemptModel? _attempt;
  Map<String, List<int>> _answers = {};
  bool _loading = true;
  bool _submitting = false;
  bool _isSavingDraft = false;
  String? _error;
  Timer? _countdownTimer;
  Timer? _autosaveTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _startOrResume();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _autosaveTimer?.cancel();
    super.dispose();
  }

  Future<void> _startOrResume() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final attempt = await ref
          .read(assessmentRemoteDataSourceProvider)
          .startOrResumeAttempt(widget.quizId);
      if (!mounted) return;
      _attempt = attempt;
      _answers = {
        for (final entry in attempt.answers.entries)
          entry.key: List<int>.from(entry.value),
      };
      if (!attempt.isSubmitted && attempt.expiresAt != null) {
        _remainingSeconds = attempt.expiresAt!
            .difference(attempt.serverTime)
            .inSeconds
            .clamp(0, 86400);
        _countdownTimer?.cancel();
        _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted) return;
          if (_remainingSeconds <= 1) {
            _countdownTimer?.cancel();
            setState(() => _remainingSeconds = 0);
            _submit(auto: true);
          } else {
            setState(() => _remainingSeconds--);
          }
        });
      }
    } on AppException catch (e) {
      _error = e.userFriendlyMessage;
    } catch (_) {
      _error = 'Unable to open quiz. Check your connection and try again.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleAnswer(QuizQuestionModel question, int optionIndex) {
    final attempt = _attempt;
    if (attempt == null || attempt.isSubmitted) return;
    setState(() {
      final current = List<int>.from(_answers[question.id] ?? const []);
      if (question.isMultiple) {
        if (current.contains(optionIndex)) {
          current.remove(optionIndex);
        } else {
          current.add(optionIndex);
        }
        _answers[question.id] = current;
      } else {
        _answers[question.id] = [optionIndex];
      }
    });
    _scheduleAutosave();
  }

  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(milliseconds: 900), () async {
      final attempt = _attempt;
      if (attempt == null || attempt.isSubmitted) return;
      if (mounted) setState(() => _isSavingDraft = true);
      try {
        await ref
            .read(assessmentRemoteDataSourceProvider)
            .saveAnswers(attemptId: attempt.id, answers: _answers);
      } catch (_) {}
      if (mounted) setState(() => _isSavingDraft = false);
    });
  }

  Future<void> _submit({bool auto = false}) async {
    final attempt = _attempt;
    if (attempt == null || attempt.isSubmitted || _submitting) return;
    if (!auto) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Submit quiz?'),
          content: Text(
            'You answered ${_answers.length} of ${attempt.questions.length} questions.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Review'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    _countdownTimer?.cancel();
    _autosaveTimer?.cancel();
    setState(() => _submitting = true);
    try {
      final graded = await ref
          .read(assessmentRemoteDataSourceProvider)
          .submitAttempt(attemptId: attempt.id, answers: _answers);
      if (widget.courseId != null) {
        ref.invalidate(courseQuizzesProvider(widget.courseId!));
      }
      if (mounted) {
        setState(() => _attempt = graded);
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
    final attempt = _attempt;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.quizTitle),
        actions: [
          if (attempt != null && !attempt.isSubmitted)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isSavingDraft)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: Text(
                          'Saving...',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    if (attempt.expiresAt != null)
                      StatusBadge(
                        label: Formatters.timestamp(_remainingSeconds),
                        backgroundColor: _remainingSeconds < 60
                            ? AppColors.dangerSoft
                            : AppColors.infoSoft,
                        textColor: _remainingSeconds < 60
                            ? AppColors.danger
                            : AppColors.primary,
                        icon: Icons.timer_outlined,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || attempt == null
          ? ErrorStateView(
              message: _error ?? 'Could not load quiz.',
              onRetry: _startOrResume,
            )
          : Column(
              children: [
                if (attempt.isSubmitted)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: attempt.passed == true
                          ? AppColors.successSoft
                          : AppColors.dangerSoft,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          attempt.passed == true
                              ? Icons.emoji_events_rounded
                              : Icons.info_outline_rounded,
                          color: attempt.passed == true
                              ? AppColors.success
                              : AppColors.danger,
                          size: 36,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                attempt.passed == true
                                    ? 'Congratulations! Passed'
                                    : 'Quiz Completed',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                'Score: ${attempt.score ?? 0}/${attempt.totalPoints} (${attempt.percent ?? 0}%)',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView.separated(
                    padding: AppSpacing.pagePadding,
                    itemCount: attempt.questions.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (context, qIndex) {
                      final question = attempt.questions[qIndex];
                      final selected = _answers[question.id] ?? const [];
                      return Card(
                        child: Padding(
                          padding: AppSpacing.cardPadding,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  StatusBadge(
                                    label: 'Q${qIndex + 1}',
                                    backgroundColor: AppColors.primarySoft,
                                    textColor: AppColors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${question.points} pt${question.points == 1 ? '' : 's'}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelSmall,
                                  ),
                                  if (question.isMultiple) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      'Select all that apply',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelSmall,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                question.text,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 12),
                              for (var i = 0; i < question.options.length; i++)
                                _OptionTile(
                                  text: question.options[i],
                                  isSelected: selected.contains(i),
                                  isCorrect:
                                      attempt.isSubmitted &&
                                      (question.correct?.contains(i) ?? false),
                                  isWrongSelection:
                                      attempt.isSubmitted &&
                                      selected.contains(i) &&
                                      !(question.correct?.contains(i) ?? false),
                                  disabled: attempt.isSubmitted,
                                  onTap: () => _toggleAnswer(question, i),
                                ),
                              if (attempt.isSubmitted &&
                                  question.explanation != null &&
                                  question.explanation!.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.infoSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Explanation: ${question.explanation!}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (!attempt.isSubmitted)
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: AppButton(
                        label: 'Submit Quiz',
                        isLoading: _submitting,
                        onPressed: () => _submit(),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.text,
    required this.isSelected,
    required this.isCorrect,
    required this.isWrongSelection,
    required this.disabled,
    required this.onTap,
  });

  final String text;
  final bool isSelected;
  final bool isCorrect;
  final bool isWrongSelection;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color borderColor = scheme.outline;
    Color bgColor = Colors.transparent;
    if (isCorrect) {
      borderColor = AppColors.success;
      bgColor = AppColors.successSoft.withValues(alpha: 0.65);
    } else if (isWrongSelection) {
      borderColor = AppColors.danger;
      bgColor = AppColors.dangerSoft.withValues(alpha: 0.65);
    } else if (isSelected) {
      borderColor = scheme.primary;
      bgColor = scheme.primaryContainer.withValues(alpha: 0.5);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: isSelected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Icon(
                isCorrect
                    ? Icons.check_circle_rounded
                    : isWrongSelection
                    ? Icons.cancel_rounded
                    : isSelected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: isCorrect
                    ? AppColors.success
                    : isWrongSelection
                    ? AppColors.danger
                    : isSelected
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  }
}
