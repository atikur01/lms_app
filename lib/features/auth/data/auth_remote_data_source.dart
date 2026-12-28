import '../../../core/network/api_client.dart';
import 'session_model.dart';
import 'user_model.dart';

class AuthResultPayload {
  const AuthResultPayload({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.sessionId,
    required this.accessTokenExpiresAt,
  });

  final UserModel user;
  final String accessToken;
  final String refreshToken;
  final String sessionId;
  final DateTime? accessTokenExpiresAt;

  factory AuthResultPayload.fromJson(Map<String, dynamic> json) {
    return AuthResultPayload(
      user: UserModel.fromJson(Map<String, dynamic>.from(json['user'] as Map)),
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      sessionId: (json['sessionId'] ?? '').toString(),
      accessTokenExpiresAt: DateTime.tryParse(
        (json['accessTokenExpiresAt'] ?? '').toString(),
      ),
    );
  }
}

class AuthRemoteDataSource {
  AuthRemoteDataSource(this._api);

  final ApiClient _api;

  Future<AuthResultPayload> login({
    required String email,
    required String password,
    required String deviceName,
  }) {
    return _api.postData(
      '/auth/login',
      skipAuth: true,
      body: {
        'email': email.trim(),
        'password': password,
        'deviceName': deviceName,
      },
      parser: (data) =>
          AuthResultPayload.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<AuthResultPayload> register({
    required String name,
    required String email,
    required String password,
    required String deviceName,
  }) {
    return _api.postData(
      '/auth/register',
      skipAuth: true,
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'deviceName': deviceName,
      },
      parser: (data) =>
          AuthResultPayload.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<void> logout(String? refreshToken) {
    return _api.postNoContent(
      '/auth/logout',
      body: refreshToken == null ? null : {'refreshToken': refreshToken},
    );
  }

  Future<void> logoutAll() {
    return _api.postNoContent('/auth/logout-all');
  }

  Future<void> forgotPassword(String email) {
    return _api.postNoContent(
      '/auth/forgot-password',
      skipAuth: true,
      body: {'email': email.trim()},
    );
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _api.postNoContent(
      '/auth/reset-password',
      skipAuth: true,
      body: {
        'email': email.trim(),
        'code': code.trim(),
        'newPassword': newPassword,
      },
    );
  }

  Future<UserModel> getMe() {
    return _api.getData(
      '/me',
      parser: (data) =>
          UserModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<UserModel> updateMe(String name) {
    return _api.patchData(
      '/me',
      body: {'name': name.trim()},
      parser: (data) =>
          UserModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return _api.postNoContent(
      '/me/password',
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
  }

  Future<List<SessionModel>> getSessions() {
    return _api.getData(
      '/auth/sessions',
      parser: (data) => (data as List)
          .whereType<Map>()
          .map((e) => SessionModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Future<void> revokeSession(String sessionId) {
    return _api.delete('/auth/sessions/$sessionId');
  }
}
