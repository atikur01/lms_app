class NoteModel {
  const NoteModel({
    required this.id,
    required this.lessonId,
    required this.body,
    required this.atSeconds,
    required this.rev,
    required this.isDirty,
    required this.createdAt,
    required this.updatedAt,
    this.lessonTitle,
    this.courseTitle,
    this.courseId,
  });

  final String id;
  final String lessonId;
  final String body;
  final int? atSeconds;
  final int rev;
  final bool isDirty;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? lessonTitle;
  final String? courseTitle;
  final String? courseId;

  factory NoteModel.fromDb(Map<String, Object?> row) {
    return NoteModel(
      id: row['id'] as String,
      lessonId: row['lesson_id'] as String,
      body: row['body'] as String,
      atSeconds: row['at_seconds'] as int?,
      rev: (row['rev'] as int?) ?? 0,
      isDirty: (row['is_dirty'] as int?) == 1,
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((row['updated_at'] ?? '').toString()) ??
          DateTime.now(),
      lessonTitle: row['lesson_title'] as String?,
      courseTitle: row['course_title'] as String?,
      courseId: row['course_id'] as String?,
    );
  }
}
