import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../../courses/data/course_models.dart';
import '../data/playback_models.dart';
import '../data/playback_repository.dart';

final playbackRepositoryProvider = Provider<PlaybackRepository>((ref) {
  return PlaybackRepository(
    api: ref.watch(apiClientProvider),
    db: ref.watch(appDatabaseProvider),
    downloadService: ref.watch(fileDownloadServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
    prefs: ref.watch(localPreferencesProvider),
  );
});

final allDownloadsProvider = FutureProvider.autoDispose<List<DownloadedLesson>>(
  (ref) {
    return ref.watch(playbackRepositoryProvider).getAllDownloads();
  },
);

final lessonDownloadProvider = FutureProvider.autoDispose
    .family<DownloadedLesson?, String>((ref, lessonId) {
      return ref.watch(playbackRepositoryProvider).getDownload(lessonId);
    });

final downloadsStorageBytesProvider = FutureProvider.autoDispose<int>((ref) {
  return ref.watch(playbackRepositoryProvider).totalBytesUsed();
});

class DownloadProgressController extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  Future<DownloadedLesson> startDownload(LessonModel lesson) async {
    state = {...state, lesson.id: 0.01};
    try {
      final result = await ref
          .read(playbackRepositoryProvider)
          .downloadLesson(
            lesson: lesson,
            onProgress: (p) {
              state = {...state, lesson.id: p.clamp(0.01, 1.0)};
            },
          );
      ref.invalidate(allDownloadsProvider);
      ref.invalidate(lessonDownloadProvider(lesson.id));
      ref.invalidate(downloadsStorageBytesProvider);
      return result;
    } finally {
      final next = {...state}..remove(lesson.id);
      state = next;
    }
  }

  void cancel(String lessonId) {
    ref.read(playbackRepositoryProvider).cancelDownload(lessonId);
    final next = {...state}..remove(lessonId);
    state = next;
  }
}

final downloadProgressProvider =
    NotifierProvider<DownloadProgressController, Map<String, double>>(
      DownloadProgressController.new,
    );
