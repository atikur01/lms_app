import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/errors/error_codes.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/storage/file_download_service.dart';
import '../../../core/storage/local_preferences.dart';
import '../../courses/data/course_models.dart';
import 'playback_models.dart';

class PlaybackRepository {
  PlaybackRepository({
    required this._api,
    required this._db,
    required this._downloadService,
    required this._connectivity,
    required this._prefs,
  });

  final ApiClient _api;
  final AppDatabase _db;
  final FileDownloadService _downloadService;
  final ConnectivityService _connectivity;
  final LocalPreferences _prefs;

  Future<PlaybackModel> getPlayback(String lessonId) {
    return _api.getData(
      '/lessons/$lessonId/playback',
      parser: (data) =>
          PlaybackModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<DownloadedLesson?> getDownload(String lessonId) async {
    final db = await _db.database;
    final rows = await db.query(
      'downloads',
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final item = DownloadedLesson.fromDb(rows.first);
    final file = File(item.filePath);
    if (!await file.exists()) {
      await db.delete(
        'downloads',
        where: 'lesson_id = ?',
        whereArgs: [lessonId],
      );
      return null;
    }
    return item;
  }

  Future<List<DownloadedLesson>> getAllDownloads() async {
    final db = await _db.database;
    final rows = await db.query('downloads', orderBy: 'downloaded_at DESC');
    final valid = <DownloadedLesson>[];
    for (final row in rows) {
      final item = DownloadedLesson.fromDb(row);
      if (await File(item.filePath).exists()) {
        valid.add(item);
      } else {
        await db.delete(
          'downloads',
          where: 'lesson_id = ?',
          whereArgs: [item.lessonId],
        );
      }
    }
    return valid;
  }

  Future<DownloadedLesson> downloadLesson({
    required LessonModel lesson,
    required void Function(double progress) onProgress,
  }) async {
    if (!_connectivity.isOnline) {
      throw const AppException(
        code: ErrorCodes.offline,
        message: 'Connect to the internet to download this lesson.',
      );
    }
    if (_prefs.wifiOnlyDownloads && !_connectivity.isWifi) {
      throw const AppException(
        code: ErrorCodes.networkError,
        message:
            'Wi-Fi only downloads is enabled. Connect to Wi-Fi or change the setting in Profile.',
      );
    }

    final playback = await getPlayback(lesson.id);
    final ext = _extensionFor(playback.mimeType, lesson.type);
    final file = await _downloadService.downloadToOffline(
      lessonId: lesson.id,
      url: playback.url,
      extension: ext,
      onProgress: onProgress,
    );
    final size = await file.length();
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final db = await _db.database;
    await db.insert(
      'downloads',
      {
        'lesson_id': lesson.id,
        'course_id': lesson.courseId,
        'media_id': lesson.mediaId,
        'title': lesson.title,
        'kind': playback.kind,
        'mime_type': playback.mimeType,
        'file_path': file.path,
        'size_bytes': size,
        'downloaded_at': nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return (await getDownload(lesson.id))!;
  }

  void cancelDownload(String lessonId) {
    _downloadService.cancel(lessonId);
  }

  Future<void> deleteDownload(String lessonId) async {
    final existing = await getDownload(lessonId);
    if (existing != null) {
      await _downloadService.deleteFile(existing.filePath);
    }
    final db = await _db.database;
    await db.delete(
      'downloads',
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
    );
  }

  Future<int> totalBytesUsed() => _downloadService.totalBytesUsed();

  String _extensionFor(String mimeType, String type) {
    final mime = mimeType.toLowerCase();
    if (mime.contains('pdf') || type == 'pdf') return '.pdf';
    if (mime.contains('mp3') || mime.contains('mpeg')) return '.mp3';
    if (mime.contains('m4a') || mime.contains('aac')) return '.m4a';
    if (mime.contains('wav')) return '.wav';
    if (mime.contains('webm')) return '.webm';
    if (type == 'audio') return '.mp3';
    return '.mp4';
  }
}
