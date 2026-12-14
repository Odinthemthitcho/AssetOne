import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure storage for AssetOne authentication tokens.
final class SecureTokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _sessionKey = 'assetone.session.v2';
  static const _legacyAccessTokenKey = 'assetone.access_token.v1';

  /// Persists both tokens and the profile as one secure record.
  Future<void> saveSession(String value) =>
      _storage.write(key: _sessionKey, value: value);

  /// Reads the session remembered on this device.
  Future<String?> readSession() => _storage.read(key: _sessionKey);

  /// Clears the remembered session and legacy JWT.
  Future<void> deleteSession() async {
    await _storage.delete(key: _sessionKey);
    await deleteLegacyAccessToken();
  }

  Future<void> deleteLegacyAccessToken() =>
      _storage.delete(key: _legacyAccessTokenKey);
}
