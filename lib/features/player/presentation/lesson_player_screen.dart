import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../core/config/app_config.dart';
import '../../../core/di/core_providers.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/errors/error_codes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../../courses/data/course_models.dart';
import '../../courses/domain/course_repository.dart';
import '../../courses/presentation/course_controllers.dart';
import '../../notes/presentation/notes_controller.dart';
import '../../notes/presentation/widgets/note_editor_sheet.dart';
import '../data/playback_models.dart';
import 'playback_controller.dart';

class LessonPlayerScreen extends ConsumerStatefulWidget {
  const LessonPlayerScreen({
    super.key,
    required this.courseId,
    required this.lessonId,
  });

  final String courseId;
  final String lessonId;

  @override
  ConsumerState<LessonPlayerScreen> createState() => _LessonPlayerScreenState();
}

class _LessonPlayerScreenState extends ConsumerState<LessonPlayerScreen>
    with WidgetsBindingObserver {
  late final CourseRepository _courseRepo;
  LessonModel? _lesson;
  ProgressModel? _progress;
  DownloadedLesson? _download;
  PlaybackModel? _playback;

  VideoPlayerController? _mediaController;
  Timer? _saveTimer;
  Timer? _positionUiTimer;

  bool _isLoading = true;
  bool _isOfflinePlayback = false;
  bool _isCompleted = false;
  bool _isRetryingExpiredUrl = false;
  double _playbackSpeed = 1.0;
  String? _mediaError;
  int _lastPositionSeconds = 0;
  Duration _currentPos = Duration.zero;
  Duration _totalDur = Duration.zero;

  @override
  void initState() {
    super.initState();
    _courseRepo = ref.read(courseRepositoryProvider);
    WidgetsBinding.instance.addObserver(this);
    _loadLesson();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    _positionUiTimer?.cancel();
    final lesson = _lesson;
    if (lesson != null) {
      unawaited(
        _courseRepo.saveProgress(
          lessonId: lesson.id,
          positionSeconds: _lastPositionSeconds,
          triggerSync: true,
        ),
      );
    }
    _mediaController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _mediaController?.pause();
      unawaited(_persistProgress(forceSync: true));
    }
  }

  Future<void> _loadLesson() async {
    setState(() {
      _isLoading = true;
      _mediaError = null;
    });
    final courseRepo = ref.read(courseRepositoryProvider);
    final playbackRepo = ref.read(playbackRepositoryProvider);

    await ref
        .read(localPreferencesProvider)
        .setLastOpenedLesson(
          courseId: widget.courseId,
          lessonId: widget.lessonId,
        );

    var lesson = await courseRepo.getLesson(widget.lessonId);
    if (lesson == null && ref.read(connectivityServiceProvider).isOnline) {
      await courseRepo.getLessons(widget.courseId, refresh: true);
      lesson = await courseRepo.getLesson(widget.lessonId);
    }

    final progress = await courseRepo.getLessonProgress(widget.lessonId);
    final download = await playbackRepo.getDownload(widget.lessonId);

    if (!mounted) return;
    _lesson = lesson;
    _progress = progress;
    _download = download;
    _isCompleted = progress?.isCompleted ?? false;
    _lastPositionSeconds = progress?.positionSeconds ?? 0;

    if (lesson != null && (lesson.type == 'video' || lesson.type == 'audio')) {
      await _initMediaPlayer(lesson, download);
    } else if (lesson != null && lesson.type == 'pdf' && download == null) {
      await _fetchRemotePlayback(lesson.id);
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchRemotePlayback(String lessonId) async {
    if (!ref.read(connectivityServiceProvider).isOnline) {
      _mediaError =
          'This lesson is not downloaded yet. Connect online to stream or download it.';
      return;
    }
    try {
      final playback = await ref
          .read(playbackRepositoryProvider)
          .getPlayback(lessonId);
      _playback = playback;
      if (_lastPositionSeconds == 0 && playback.resumeAtSeconds > 0) {
        _lastPositionSeconds = playback.resumeAtSeconds;
      }
    } on AppException catch (e) {
      _mediaError = e.userFriendlyMessage;
    } catch (_) {
      _mediaError = 'Could not load playback source.';
    }
  }

  Future<void> _initMediaPlayer(
    LessonModel lesson,
    DownloadedLesson? download,
  ) async {
    _mediaController?.dispose();
    _mediaController = null;
    _mediaError = null;

    VideoPlayerController? ctrl;
    if (download != null && await File(download.filePath).exists()) {
      _isOfflinePlayback = true;
      ctrl = VideoPlayerController.file(File(download.filePath));
    } else {
      _isOfflinePlayback = false;
      await _fetchRemotePlayback(lesson.id);
      if (_playback == null) return;
      final url = AppConfig.resolveUrl(_playback!.preferredStreamUrl);
      ctrl = VideoPlayerController.networkUrl(Uri.parse(url));
    }

    try {
      await ctrl.initialize();
      if (_lastPositionSeconds > 3 &&
          _lastPositionSeconds < ctrl.value.duration.inSeconds - 2) {
        await ctrl.seekTo(Duration(seconds: _lastPositionSeconds));
      }
      ctrl.addListener(_onPlayerUpdate);
      _mediaController = ctrl;
      _totalDur = ctrl.value.duration;
      _currentPos = ctrl.value.position;

      _saveTimer?.cancel();
      _saveTimer = Timer.periodic(
        AppConfig.progressSaveInterval,
        (_) => unawaited(_persistProgress(forceSync: false)),
      );
      _positionUiTimer?.cancel();
      _positionUiTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) {
          if (!mounted || _mediaController == null) return;
          final val = _mediaController!.value;
          setState(() {
            _currentPos = val.position;
            _totalDur = val.duration;
          });
        },
      );
    } catch (_) {
      if (!_isOfflinePlayback && !_isRetryingExpiredUrl) {
        _isRetryingExpiredUrl = true;
        await _fetchRemotePlayback(lesson.id);
        await _initMediaPlayer(lesson, download);
        _isRetryingExpiredUrl = false;
        return;
      }
      _mediaError =
          'Unable to play media right now. Try downloading the lesson for reliable offline playback.';
    }
  }

  void _onPlayerUpdate() {
    final ctrl = _mediaController;
    if (ctrl == null) return;
    final val = ctrl.value;
    if (val.position.inSeconds > 0) {
      _lastPositionSeconds = val.position.inSeconds;
    }
    if (val.duration.inSeconds > 0 &&
        val.position.inSeconds >= (val.duration.inSeconds * 0.92).round() &&
        !_isCompleted) {
      _isCompleted = true;
      unawaited(_persistProgress(forceSync: true, markComplete: true));
      if (mounted) setState(() {});
    }
    if (val.hasError && !_isOfflinePlayback && !_isRetryingExpiredUrl) {
      final errDesc = val.errorDescription ?? '';
      if (errDesc.contains('401') ||
          errDesc.contains(ErrorCodes.mediaUrlExpired)) {
        _isRetryingExpiredUrl = true;
        final lesson = _lesson;
        if (lesson != null) {
          unawaited(
            _initMediaPlayer(lesson, _download).whenComplete(() {
              _isRetryingExpiredUrl = false;
            }),
          );
        }
      }
    }
  }

  Future<void> _persistProgress({
    required bool forceSync,
    bool? markComplete,
  }) async {
    final lesson = _lesson;
    if (lesson == null) return;
    await _courseRepo.saveProgress(
      lessonId: lesson.id,
      positionSeconds: _lastPositionSeconds,
      completed: markComplete,
      triggerSync: forceSync,
    );
    if (forceSync && mounted) {
      ref.invalidate(courseProgressMapProvider(widget.courseId));
      ref.invalidate(myCoursesProvider);
    }
  }

  Future<void> _toggleComplete() async {
    final next = !_isCompleted;
    setState(() => _isCompleted = next);
    await _persistProgress(forceSync: true, markComplete: next);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            next
                ? 'Lesson marked as complete! Progress saved.'
                : 'Lesson marked as in progress.',
          ),
        ),
      );
    }
  }

  Future<void> _downloadCurrentLesson() async {
    final lesson = _lesson;
    if (lesson == null) return;
    try {
      final dl = await ref
          .read(downloadProgressProvider.notifier)
          .startDownload(lesson);
      if (mounted) {
        setState(() => _download = dl);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved for offline learning!')),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.userFriendlyMessage)),
        );
      }
    }
  }

  Future<void> _addNote() async {
    final atSecs = (_lesson?.type == 'video' || _lesson?.type == 'audio')
        ? _lastPositionSeconds
        : null;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          NoteEditorSheet(lessonId: widget.lessonId, initialAtSeconds: atSecs),
    );
    ref.invalidate(lessonNotesProvider(widget.lessonId));
  }

  @override
  Widget build(BuildContext context) {
    final lesson = _lesson;
    final notesAsync = ref.watch(lessonNotesProvider(widget.lessonId));
    final dlProgress = ref.watch(downloadProgressProvider)[widget.lessonId];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          lesson?.title ?? 'Lesson',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (lesson != null && lesson.isPlayableMedia)
            dlProgress != null
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          value: dlProgress,
                          strokeWidth: 2.5,
                        ),
                      ),
                    ),
                  )
                : IconButton(
                    tooltip: _download != null
                        ? 'Available offline'
                        : 'Download offline',
                    icon: Icon(
                      _download != null
                          ? Icons.download_done_rounded
                          : Icons.download_for_offline_outlined,
                      color: _download != null ? AppColors.success : null,
                    ),
                    onPressed: _download != null ? null : _downloadCurrentLesson,
                  ),
        ],
      ),
      floatingActionButton: lesson == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _addNote,
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Add Note'),
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : lesson == null
          ? const EmptyStateView(
              icon: Icons.error_outline_rounded,
              title: 'Lesson not found',
              subtitle: 'Sync your course online to load this lesson.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (lesson.type == 'video' || lesson.type == 'audio')
                  _buildMediaSection(lesson)
                else if (lesson.type == 'pdf')
                  _buildPdfSection(),
                Padding(
                  padding: AppSpacing.pagePadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          StatusBadge(
                            label: lesson.type.toUpperCase(),
                            backgroundColor: AppColors.primarySoft,
                            textColor: AppColors.primary,
                          ),
                          if (_isOfflinePlayback || _download != null)
                            const StatusBadge(
                              label: 'Offline Ready',
                              backgroundColor: AppColors.successSoft,
                              textColor: AppColors.success,
                              icon: Icons.offline_pin_rounded,
                            ),
                          if (_playback?.hlsUrl != null && !_isOfflinePlayback)
                            const StatusBadge(
                              label: 'Adaptive HLS',
                              backgroundColor: AppColors.secondarySoft,
                              textColor: AppColors.secondary,
                              icon: Icons.hd_outlined,
                            ),
                          if ((_progress?.positionSeconds ?? 0) > 5)
                            StatusBadge(
                              label:
                                  'Resumed ${Formatters.timestamp(_progress!.positionSeconds)}',
                              backgroundColor: AppColors.infoSoft,
                              textColor: AppColors.primaryDark,
                              icon: Icons.history_rounded,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        lesson.title,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 14),
                      AppButton(
                        label: _isCompleted
                            ? 'Completed — Tap to Undo'
                            : 'Mark Lesson Complete',
                        icon: _isCompleted
                            ? Icons.check_circle_rounded
                            : Icons.check_circle_outline_rounded,
                        outlined: _isCompleted,
                        onPressed: _toggleComplete,
                      ),
                      if (lesson.content != null &&
                          lesson.content!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xl),
                        Text(
                          'Lesson Reading',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Card(
                          child: Padding(
                            padding: AppSpacing.cardPadding,
                            child: SelectableText(
                              lesson.content!,
                              style: Theme.of(
                                context,
                              ).textTheme.bodyLarge?.copyWith(height: 1.65),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xxl),
                      Row(
                        children: [
                          Text(
                            'Lesson Notes',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _addNote,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('New'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      notesAsync.when(
                        loading: () => const SkeletonBox(height: 70),
                        error: (_, _) => const SizedBox.shrink(),
                        data: (notes) {
                          if (notes.isEmpty) {
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'No notes on this lesson yet. Tap "Add Note" to bookmark key moments offline.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                            );
                          }
                          return Column(
                            children: [
                              for (final note in notes) ...[
                                Card(
                                  child: ListTile(
                                    title: Text(note.body),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Row(
                                        children: [
                                          if (note.atSeconds != null)
                                            InkWell(
                                              onTap: () {
                                                _mediaController?.seekTo(
                                                  Duration(
                                                    seconds: note.atSeconds!,
                                                  ),
                                                );
                                              },
                                              child: StatusBadge(
                                                label: Formatters.timestamp(
                                                  note.atSeconds,
                                                ),
                                                backgroundColor:
                                                    AppColors.primarySoft,
                                                textColor: AppColors.primary,
                                                icon: Icons.play_arrow_rounded,
                                              ),
                                            ),
                                          if (note.atSeconds != null)
                                            const SizedBox(width: 8),
                                          Text(
                                            note.isDirty
                                                ? 'Pending sync'
                                                : Formatters.relativeTime(
                                                    note.updatedAt,
                                                  ),
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 19,
                                        color: AppColors.danger,
                                      ),
                                      onPressed: () async {
                                        await ref
                                            .read(noteRepositoryProvider)
                                            .deleteNote(note);
                                        ref.invalidate(
                                          lessonNotesProvider(widget.lessonId),
                                        );
                                        ref.invalidate(allNotesProvider);
                                      },
                                    ),
                                    onTap: () async {
                                      await showModalBottomSheet<bool>(
                                        context: context,
                                        isScrollControlled: true,
                                        builder: (_) => NoteEditorSheet(
                                          lessonId: widget.lessonId,
                                          existing: note,
                                        ),
                                      );
                                      ref.invalidate(
                                        lessonNotesProvider(widget.lessonId),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildMediaSection(LessonModel lesson) {
    final ctrl = _mediaController;
    if (_mediaError != null) {
      return Container(
        height: 220,
        color: const Color(0xFF0F172A),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: Colors.white70,
                size: 36,
              ),
              const SizedBox(height: 10),
              Text(
                _mediaError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _loadLesson,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (ctrl == null || !ctrl.value.isInitialized) {
      return Container(
        height: 220,
        color: const Color(0xFF0F172A),
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    final isAudio = lesson.type == 'audio';
    final maxMs = _totalDur.inMilliseconds.clamp(1, 1 << 31);
    final posMs = _currentPos.inMilliseconds.clamp(0, maxMs);

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          if (!isAudio)
            AspectRatio(
              aspectRatio: ctrl.value.aspectRatio > 0
                  ? ctrl.value.aspectRatio
                  : 16 / 9,
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    if (ctrl.value.isPlaying) {
                      ctrl.pause();
                      unawaited(_persistProgress(forceSync: true));
                    } else {
                      ctrl.play();
                    }
                  });
                },
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    VideoPlayer(ctrl),
                    if (!ctrl.value.isPlaying)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(14),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                  ],
                ),
              ),
            )
          else
            Container(
              height: 160,
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primaryDark, AppColors.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.headphones_rounded, size: 54, color: Colors.white),
                  SizedBox(height: 8),
                  Text(
                    'Audio Lesson',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    trackHeight: 3,
                  ),
                  child: Slider(
                    value: posMs.toDouble(),
                    max: maxMs.toDouble(),
                    activeColor: AppColors.primaryLight,
                    inactiveColor: Colors.white24,
                    onChanged: (value) {
                      ctrl.seekTo(Duration(milliseconds: value.toInt()));
                    },
                    onChangeEnd: (_) => unawaited(_persistProgress(forceSync: false)),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      color: Colors.white,
                      icon: const Icon(Icons.replay_10_rounded),
                      onPressed: () {
                        final target =
                            _currentPos - const Duration(seconds: 10);
                        ctrl.seekTo(
                          target.isNegative ? Duration.zero : target,
                        );
                      },
                    ),
                    IconButton(
                      color: Colors.white,
                      icon: Icon(
                        ctrl.value.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 30,
                      ),
                      onPressed: () {
                        setState(() {
                          if (ctrl.value.isPlaying) {
                            ctrl.pause();
                            unawaited(_persistProgress(forceSync: true));
                          } else {
                            ctrl.play();
                          }
                        });
                      },
                    ),
                    IconButton(
                      color: Colors.white,
                      icon: const Icon(Icons.forward_10_rounded),
                      onPressed: () {
                        final target =
                            _currentPos + const Duration(seconds: 10);
                        ctrl.seekTo(target > _totalDur ? _totalDur : target);
                      },
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${Formatters.timestamp(_currentPos.inSeconds)} / ${Formatters.timestamp(_totalDur.inSeconds)}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    PopupMenuButton<double>(
                      tooltip: 'Playback speed',
                      initialValue: _playbackSpeed,
                      onSelected: (speed) {
                        ctrl.setPlaybackSpeed(speed);
                        setState(() {
                          _playbackSpeed = speed;
                        });
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 0.75, child: Text('0.75x')),
                        PopupMenuItem(value: 1.0, child: Text('1.0x')),
                        PopupMenuItem(value: 1.25, child: Text('1.25x')),
                        PopupMenuItem(value: 1.5, child: Text('1.5x')),
                        PopupMenuItem(value: 2.0, child: Text('2.0x')),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white12,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${_playbackSpeed}x',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfSection() {
    final download = _download;
    if (download != null) {
      return SizedBox(
        height: 440,
        child: PDFView(
          source: PdfSource.file(download.filePath),
          fitPolicy: FitPolicy.WIDTH,
        ),
      );
    }
    if (_playback != null) {
      return SizedBox(
        height: 440,
        child: PDFView(
          source: PdfSource.network(
            Uri.parse(AppConfig.resolveUrl(_playback!.url)),
          ),
          fitPolicy: FitPolicy.WIDTH,
        ),
      );
    }
    return Container(
      height: 220,
      color: AppColors.lightSurfaceMuted,
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.picture_as_pdf_outlined,
              size: 40,
              color: AppColors.primary,
            ),
            const SizedBox(height: 8),
            Text(
              _mediaError ?? 'Connect online to read or download this PDF.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _loadLesson,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
