import 'package:uuid/uuid.dart';

import '../../../core/sync/sync_engine.dart';
import '../domain/note_repository.dart';
import 'note_local_data_source.dart';
import 'note_model.dart';

class NoteRepositoryImpl implements NoteRepository {
  NoteRepositoryImpl({
    required this._local,
    required this._syncEngine,
  });

  final NoteLocalDataSource _local;
  final SyncEngine _syncEngine;
  final _uuid = const Uuid();

  @override
  Future<List<NoteModel>> getNotes({String? lessonId, String? query}) {
    return _local.getNotes(lessonId: lessonId, query: query);
  }

  @override
  Future<NoteModel> createNote({
    required String lessonId,
    required String body,
    int? atSeconds,
  }) async {
    final id = _uuid.v4();
    await _local.upsertLocal(
      id: id,
      lessonId: lessonId,
      body: body.trim(),
      atSeconds: atSeconds,
      rev: 0,
    );
    await _syncEngine.enqueueMutation(
      type: 'note.upsert',
      entityId: id,
      payload: {
        'id': id,
        'lessonId': lessonId,
        'body': body.trim(),
        'atSeconds': atSeconds,
      },
    );
    return (await _local.getNote(id))!;
  }

  @override
  Future<NoteModel> updateNote({
    required NoteModel existing,
    required String body,
    int? atSeconds,
  }) async {
    await _local.upsertLocal(
      id: existing.id,
      lessonId: existing.lessonId,
      body: body.trim(),
      atSeconds: atSeconds,
      rev: existing.rev,
    );
    await _syncEngine.enqueueMutation(
      type: 'note.upsert',
      entityId: existing.id,
      baseRev: existing.rev > 0 ? existing.rev : null,
      payload: {
        'id': existing.id,
        'lessonId': existing.lessonId,
        'body': body.trim(),
        'atSeconds': atSeconds,
      },
    );
    return (await _local.getNote(existing.id))!;
  }

  @override
  Future<void> deleteNote(NoteModel note) async {
    await _local.deleteLocal(note.id);
    await _syncEngine.enqueueMutation(
      type: 'note.delete',
      entityId: note.id,
      baseRev: note.rev > 0 ? note.rev : null,
      payload: {'id': note.id},
    );
  }
}
