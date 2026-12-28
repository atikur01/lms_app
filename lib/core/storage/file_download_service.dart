import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';

class FileDownloadService {
  FileDownloadService(this._dio);

  final Dio _dio;
  final Map<String, CancelToken> _activeTokens = {};

  Future<Directory> _downloadsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'offline_lessons'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> downloadToOffline({
    required String lessonId,
    required String url,
    required String extension,
    required void Function(double progress) onProgress,
  }) async {
    cancel(lessonId);
    final cancelToken = CancelToken();
    _activeTokens[lessonId] = cancelToken;

    final dir = await _downloadsDir();
    final safeExt = extension.startsWith('.') ? extension : '.$extension';
    final targetPath = p.join(dir.path, '$lessonId$safeExt');
    final tempPath = '$targetPath.part';

    try {
      await _dio.download(
        AppConfig.resolveUrl(url),
        tempPath,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(receiveTimeout: const Duration(minutes: 5)),
        onReceiveProgress: (received, total) {
          if (total > 0) {
            onProgress(received / total);
          }
        },
      );
      final tempFile = File(tempPath);
      final targetFile = File(targetPath);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      return await tempFile.rename(targetPath);
    } finally {
      _activeTokens.remove(lessonId);
    }
  }

  void cancel(String lessonId) {
    final token = _activeTokens.remove(lessonId);
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled by user');
    }
  }

  Future<void> deleteFile(String filePath) async {
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> clearAll() async {
    for (final token in _activeTokens.values) {
      if (!token.isCancelled) token.cancel();
    }
    _activeTokens.clear();
    final dir = await _downloadsDir();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  Future<int> totalBytesUsed() async {
    final dir = await _downloadsDir();
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }
}
