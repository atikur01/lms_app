import '../data/note_model.dart';

abstract interface class NoteRepository {
  Future<List<NoteModel>> getNotes({String? lessonId, String? query});
  Future<NoteModel> createNote({
    required String lessonId,
    required String body,
    int? atSeconds,
  });
  Future<NoteModel> updateNote({
    required NoteModel existing,
    required String body,
    int? atSeconds,
  });
  Future<void> deleteNote(NoteModel note);
}
