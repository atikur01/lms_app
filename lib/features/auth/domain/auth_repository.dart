import '../data/session_model.dart';
import '../data/user_model.dart';

abstract interface class AuthRepository {
  Future<UserModel?> restoreSession();
  Future<UserModel> login({required String email, required String password});
  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
  });
  Future<void> logout();
  Future<void> logoutAll();
  Future<void> clearLocalSession();
  Future<void> forgotPassword(String email);
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });
  Future<UserModel> refreshProfile();
  Future<UserModel> updateProfile(String name);
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<List<SessionModel>> getSessions();
  Future<void> revokeSession(String sessionId);
}
