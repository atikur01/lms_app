class PlaybackModel {
  const PlaybackModel({
    required this.lessonId,
    required this.kind,
    required this.mimeType,
    required this.sizeBytes,
    required this.durationSeconds,
    required this.url,
    required this.hlsUrl,
    required this.urlExpiresAt,
    required this.resumeAtSeconds,
  });

  final String lessonId;
  final String kind;
  final String mimeType;
  final int sizeBytes;
  final int? durationSeconds;
  final String url;
  final String? hlsUrl;
  final DateTime? urlExpiresAt;
  final int resumeAtSeconds;

  String get preferredStreamUrl =>
      (hlsUrl != null && hlsUrl!.isNotEmpty) ? hlsUrl! : url;

  bool get isExpiringSoon {
    final expiry = urlExpiresAt;
    if (expiry == null) return false;
    return DateTime.now().isAfter(expiry.subtract(const Duration(minutes: 1)));
  }

  factory PlaybackModel.fromJson(Map<String, dynamic> json) {
    return PlaybackModel(
      lessonId: (json['lessonId'] ?? '').toString(),
      kind: (json['kind'] ?? 'video').toString(),
      mimeType: (json['mimeType'] ?? '').toString(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      url: (json['url'] ?? '').toString(),
      hlsUrl: json['hlsUrl']?.toString(),
      urlExpiresAt: DateTime.tryParse((json['urlExpiresAt'] ?? '').toString()),
      resumeAtSeconds: (json['resumeAtSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

class DownloadedLesson {
  const DownloadedLesson({
    required this.lessonId,
    required this.courseId,
    required this.mediaId,
    required this.title,
    required this.kind,
    required this.mimeType,
    required this.filePath,
    required this.sizeBytes,
    required this.downloadedAt,
  });

  final String lessonId;
  final String courseId;
  final String? mediaId;
  final String title;
  final String kind;
  final String mimeType;
  final String filePath;
  final int sizeBytes;
  final DateTime downloadedAt;

  factory DownloadedLesson.fromDb(Map<String, Object?> row) {
    return DownloadedLesson(
      lessonId: row['lesson_id'] as String,
      courseId: row['course_id'] as String,
      mediaId: row['media_id'] as String?,
      title: row['title'] as String,
      kind: row['kind'] as String,
      mimeType: row['mime_type'] as String,
      filePath: row['file_path'] as String,
      sizeBytes: (row['size_bytes'] as int?) ?? 0,
      downloadedAt:
          DateTime.tryParse((row['downloaded_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}
