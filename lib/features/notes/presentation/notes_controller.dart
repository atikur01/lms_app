import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/sync/sync_models.dart';
import '../data/note_local_data_source.dart';
import '../data/note_model.dart';
import '../data/note_repository_impl.dart';
import '../domain/note_repository.dart';

final noteLocalDataSourceProvider = Provider<NoteLocalDataSource>((ref) {
  return NoteLocalDataSource(ref.watch(appDatabaseProvider));
});

final noteRepositoryProvider = Provider<NoteRepository>((ref) {
  return NoteRepositoryImpl(
    local: ref.watch(noteLocalDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
});

class NoteSearchQueryController extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) => state = value;
}

final noteSearchQueryProvider =
    NotifierProvider<NoteSearchQueryController, String>(
      NoteSearchQueryController.new,
    );

final allNotesProvider = FutureProvider<List<NoteModel>>((ref) {
  ref.watch(syncDataChangedProvider);
  final query = ref.watch(noteSearchQueryProvider);
  return ref.watch(noteRepositoryProvider).getNotes(query: query);
});

final lessonNotesProvider = FutureProvider.autoDispose
    .family<List<NoteModel>, String>((ref, lessonId) {
      ref.watch(syncDataChangedProvider);
      return ref.watch(noteRepositoryProvider).getNotes(lessonId: lessonId);
    });

final syncConflictsProvider = FutureProvider.autoDispose<List<SyncConflict>>((
  ref,
) {
  ref.watch(syncDataChangedProvider);
  ref.watch(syncSnapshotProvider);
  return ref.watch(syncEngineProvider).getConflicts();
});
