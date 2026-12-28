abstract final class AppConfig {
  static const String appName = 'LearnFlow';
  static const String baseUrl = 'https://jobs-task-api.bornocode.com/api/v1';
  static const String wsUrl = 'wss://jobs-task-api.bornocode.com/ws';
  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 30);
  static const int syncPullLimit = 100;
  static const int syncPushBatchSize = 50;
  static const int defaultPageLimit = 20;
  static const int maxRetryAttempts = 3;
  static const Duration progressSaveInterval = Duration(seconds: 10);
  static const String studentDemoEmail = 'student@lms.test';
  static const String studentDemoPassword = 'password123';

  static String resolveUrl(String pathOrUrl) {
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      return pathOrUrl;
    }
    final uri = Uri.parse(baseUrl);
    final origin = '${uri.scheme}://${uri.authority}';
    if (pathOrUrl.startsWith('/')) {
      return '$origin$pathOrUrl';
    }
    return '$baseUrl/$pathOrUrl';
  }
}
