import 'dart:convert';
import 'dart:io';

import '../../../core/database/app_database.dart';
import '../../../core/storage/file_download_service.dart';
import '../../../core/storage/local_preferences.dart';
import '../../../core/storage/secure_token_storage.dart';
import '../domain/auth_repository.dart';
import 'auth_remote_data_source.dart';
import 'session_model.dart';
import 'user_model.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required this._remote,
    required this._tokenStorage,
    required this._prefs,
    required this._db,
    required this._downloadService,
  });

  final AuthRemoteDataSource _remote;
  final SecureTokenStorage _tokenStorage;
  final LocalPreferences _prefs;
  final AppDatabase _db;
  final FileDownloadService _downloadService;

  String get _deviceName => 'LearnFlow ${Platform.operatingSystem}';

  @override
  Future<UserModel?> restoreSession() async {
    final tokens = await _tokenStorage.read();
    if (tokens == null) return null;
    final cachedJson = _prefs.cachedUserJson;
    if (cachedJson != null && cachedJson.isNotEmpty) {
      try {
        return UserModel.fromJson(
          Map<String, dynamic>.from(jsonDecode(cachedJson) as Map),
        );
      } catch (_) {}
    }
    try {
      final user = await _remote.getMe();
      await _prefs.setCachedUserJson(jsonEncode(user.toJson()));
      return user;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final result = await _remote.login(
      email: email,
      password: password,
      deviceName: _deviceName,
    );
    await _persistAuth(result);
    return result.user;
  }

  @override
  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await _remote.register(
      name: name,
      email: email,
      password: password,
      deviceName: _deviceName,
    );
    await _persistAuth(result);
    return result.user;
  }

  Future<void> _persistAuth(AuthResultPayload result) async {
    await _tokenStorage.save(
      StoredTokens(
        accessToken: result.accessToken,
        refreshToken: result.refreshToken,
        sessionId: result.sessionId,
        accessTokenExpiresAt: result.accessTokenExpiresAt,
      ),
    );
    await _prefs.setCachedUserJson(jsonEncode(result.user.toJson()));
  }

  @override
  Future<void> logout() async {
    final tokens = await _tokenStorage.read();
    try {
      await _remote.logout(tokens?.refreshToken);
    } catch (_) {}
    await clearLocalSession();
  }

  @override
  Future<void> logoutAll() async {
    await _remote.logoutAll();
    await clearLocalSession();
  }

  @override
  Future<void> clearLocalSession() async {
    await _tokenStorage.clear();
    await _prefs.clearUserSessionData();
    await _db.clearAllUserTables();
    try {
      await _downloadService.clearAll();
    } catch (_) {}
  }

  @override
  Future<void> forgotPassword(String email) => _remote.forgotPassword(email);

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _remote.resetPassword(
      email: email,
      code: code,
      newPassword: newPassword,
    );
  }

  @override
  Future<UserModel> refreshProfile() async {
    final user = await _remote.getMe();
    await _prefs.setCachedUserJson(jsonEncode(user.toJson()));
    return user;
  }

  @override
  Future<UserModel> updateProfile(String name) async {
    final user = await _remote.updateMe(name);
    await _prefs.setCachedUserJson(jsonEncode(user.toJson()));
    return user;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return _remote.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  @override
  Future<List<SessionModel>> getSessions() => _remote.getSessions();

  @override
  Future<void> revokeSession(String sessionId) =>
      _remote.revokeSession(sessionId);
}
