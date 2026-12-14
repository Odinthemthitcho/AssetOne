import 'dart:convert';
import 'dart:developer' as developer;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/local_storage.dart';
import '../../../core/storage/secure_token_storage.dart';
import 'api_session.dart';
import 'local_auth.dart';

/// Authentication and device session lifecycle for the AssetOne API.
final class ApiAuth {
  ApiAuth({
    required ApiClient apiClient,
    required SecureTokenStorage tokenStorage,
    required this._profileStorage,
    DateTime Function()? now,
  }) : _api = apiClient,
       _tokens = tokenStorage,
       _now = now ?? DateTime.now;

  final ApiClient _api;
  final SecureTokenStorage _tokens;
  final LocalStorage _profileStorage;
  final DateTime Function() _now;
  static const _legacyProfileKey = 'auth.api.profile.v1';

  ApiSession? _session;
  Future<String?>? _refreshing;
  bool _remember = false;

  bool get hasSession => _session != null;
  String? get currentAccessToken => _session?.accessToken;

  Future<LocalProfile> register(String name, String email, String password) =>
      _authenticate('/api/auth/register', {
        'fullName': name.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
      }, remember: true);

  Future<LocalProfile> signIn(
    String email,
    String password, {
    required bool remember,
  }) => _authenticate('/api/auth/login', {
    'email': email.trim().toLowerCase(),
    'password': password,
    'rememberMe': remember,
  }, remember: remember);

  Future<LocalProfile> _authenticate(
    String endpoint,
    Map<String, Object?> body, {
    required bool remember,
  }) async {
    try {
      final response = await _api.post(
        endpoint,
        body: body,
        authenticated: false,
      );
      final session = ApiSession.fromData(response['data']);
      if (remember) {
        await _tokens.saveSession(session.encode());
      } else {
        await _tokens.deleteSession();
      }
      _remember = remember;
      _session = session;
      return session.profile;
    } on ApiException catch (error) {
      throw AuthException(error.message);
    } on FormatException {
      throw const AuthException('Máy chủ trả về phiên đăng nhập không hợp lệ.');
    }
  }

  /// Opens a previously remembered profile without requiring the network.
  Future<LocalProfile?> restore() async {
    final raw = await _tokens.readSession();
    if (raw == null) {
      _session = null;
      _remember = false;
      await _tokens.deleteLegacyAccessToken();
      await _profileStorage.delete(_legacyProfileKey);
      return null;
    }
    try {
      final restored = ApiSession.fromData(jsonDecode(raw));
      if (restored.refreshExpiresAt.isAfter(_now())) {
        _remember = true;
        _session = restored;
        return restored.profile;
      }
    } on FormatException {
      developer.log('Invalid stored session', name: 'AssetOne Auth');
    }
    await _clearLocalSession();
    return null;
  }

  /// Returns available credentials, coalescing simultaneous refreshes.
  Future<String?> getAccessToken() async {
    final session = _session;
    if (session == null) return null;
    if (session.accessExpiresAt.isAfter(
      _now().add(const Duration(seconds: 30)),
    )) {
      return session.accessToken;
    }
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight;
    final refresh = _refresh(session);
    _refreshing = refresh;
    try {
      return await refresh;
    } finally {
      _refreshing = null;
    }
  }

  Future<String?> _refresh(ApiSession previous) async {
    if (!previous.refreshExpiresAt.isAfter(_now())) {
      await invalidate(previous.accessToken);
      return null;
    }
    try {
      final result = await _api.post(
        '/api/auth/refresh',
        body: {'refreshToken': previous.refreshToken},
        authenticated: false,
      );
      final next = ApiSession.fromData(result['data']);
      if (!identical(_session, previous)) return null;
      if (next.sessionId != previous.sessionId ||
          next.profile.id != previous.profile.id) {
        throw const FormatException('Session changed during refresh');
      }
      // Keep the rotated token in memory if the device write fails so that
      // another network request cannot reuse the single-use refresh token.
      _session = next;
      if (_remember) await _tokens.saveSession(next.encode());
      return next.accessToken;
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      await invalidate(previous.accessToken);
      return null;
    } on FormatException {
      throw const ApiException('Máy chủ trả về phiên đăng nhập không hợp lệ.');
    }
  }

  /// Discards a rejected session only if it still belongs to that request.
  Future<bool> invalidate(String rejectedAccessToken) async {
    if (_session?.accessToken != rejectedAccessToken) return false;
    await _clearLocalSession();
    return true;
  }

  /// Clears this device and reports whether server-side revocation succeeded.
  Future<bool> signOut() async {
    try {
      await _refreshing;
    } on Exception {
      developer.log('Refresh stopped during sign-out', name: 'AssetOne Auth');
    }
    final token = _session?.refreshToken;
    await _clearLocalSession();
    if (token == null) return true;
    try {
      await _api.post(
        '/api/auth/logout',
        body: {'refreshToken': token},
        authenticated: false,
      );
      return true;
    } on ApiException {
      return false;
    }
  }

  /// Confirms server-side erasure using the current password.
  Future<void> deleteAccount(String password) async {
    try {
      await _api.post(
        '/api/auth/account/delete',
        body: {'password': password, 'confirm': true},
      );
    } on ApiException catch (error) {
      throw AuthException(error.message);
    }
  }

  Future<void> clearDeletedSession() => _clearLocalSession();

  Future<void> _clearLocalSession() async {
    _session = null;
    _remember = false;
    await _tokens.deleteSession();
    await _profileStorage.delete(_legacyProfileKey);
  }

  String? _resetId;
  String? _ticket;

  Future<Map<String, Object?>> _resetCall(
    String path,
    Map<String, Object?> body,
  ) async {
    try {
      return await _api.post(
        '/api/auth/reset/$path',
        body: body,
        authenticated: false,
      );
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<ResetChallenge> requestReset(String email) async {
    final address = email.trim().toLowerCase();
    final result = await _resetCall('request', {'email': address});
    final id = result['challengeId'];
    if (id is! String || id.isEmpty) {
      throw const AuthException('Không nhận được phiên xác nhận.');
    }
    _resetId = id;
    _ticket = null;
    final now = DateTime.now();
    return ResetChallenge(
      address,
      '',
      now.add(const Duration(minutes: 10)),
      now.add(const Duration(minutes: 1)),
    );
  }

  Future<void> verify(ResetChallenge reset, String code) async {
    final result = await _resetCall('verify', {
      'challengeId': _resetId,
      'code': code.trim(),
    });
    final value = result['ticket'];
    if (value is! String || value.isEmpty) {
      throw const AuthException('Không thể xác nhận mã.');
    }
    _ticket = value;
  }

  Future<void> resetPassword(ResetChallenge reset, String password) async {
    if (_ticket == null) {
      throw const AuthException('Vui lòng xác nhận mã trước.');
    }
    await _resetCall('confirm', {
      'challengeId': _resetId,
      'ticket': _ticket,
      'password': password,
    });
    _ticket = null;
    _resetId = null;
    await _clearLocalSession();
  }
}
