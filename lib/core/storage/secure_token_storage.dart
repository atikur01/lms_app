import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredTokens {
  const StoredTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.sessionId,
    required this.accessTokenExpiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final String sessionId;
  final DateTime? accessTokenExpiresAt;

  bool get isExpiringSoon {
    final expiry = accessTokenExpiresAt;
    if (expiry == null) return false;
    return DateTime.now().isAfter(expiry.subtract(const Duration(seconds: 45)));
  }
}

class SecureTokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _accessTokenKey = 'auth.accessToken';
  static const _refreshTokenKey = 'auth.refreshToken';
  static const _sessionIdKey = 'auth.sessionId';
  static const _expiresAtKey = 'auth.accessTokenExpiresAt';

  final FlutterSecureStorage _storage;
  StoredTokens? _cached;

  Future<StoredTokens?> read() async {
    if (_cached != null) return _cached;
    final accessToken = await _storage.read(key: _accessTokenKey);
    final refreshToken = await _storage.read(key: _refreshTokenKey);
    final sessionId = await _storage.read(key: _sessionIdKey);
    final expiresAtRaw = await _storage.read(key: _expiresAtKey);
    if (accessToken == null ||
        accessToken.isEmpty ||
        refreshToken == null ||
        refreshToken.isEmpty) {
      return null;
    }
    _cached = StoredTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      sessionId: sessionId ?? '',
      accessTokenExpiresAt: expiresAtRaw != null
          ? DateTime.tryParse(expiresAtRaw)
          : null,
    );
    return _cached;
  }

  Future<void> save(StoredTokens tokens) async {
    _cached = tokens;
    await Future.wait([
      _storage.write(key: _accessTokenKey, value: tokens.accessToken),
      _storage.write(key: _refreshTokenKey, value: tokens.refreshToken),
      _storage.write(key: _sessionIdKey, value: tokens.sessionId),
      _storage.write(
        key: _expiresAtKey,
        value: tokens.accessTokenExpiresAt?.toIso8601String() ?? '',
      ),
    ]);
  }

  Future<void> clear() async {
    _cached = null;
    await Future.wait([
      _storage.delete(key: _accessTokenKey),
      _storage.delete(key: _refreshTokenKey),
      _storage.delete(key: _sessionIdKey),
      _storage.delete(key: _expiresAtKey),
    ]);
  }
}
