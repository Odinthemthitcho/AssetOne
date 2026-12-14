import 'dart:convert';

import 'local_auth.dart';

/// Server-issued credentials held together with the profile that owns them.
final class ApiSession {
  const ApiSession._({
    required this.profile,
    required this.accessToken,
    required this.refreshToken,
    required this.accessExpiresAt,
    required this.refreshExpiresAt,
    required this.sessionId,
  });

  final LocalProfile profile;
  final String accessToken;
  final String refreshToken;
  final DateTime accessExpiresAt;
  final DateTime refreshExpiresAt;
  final String sessionId;

  factory ApiSession.fromData(Object? data) {
    if (data is! Map ||
        data['user'] is! Map ||
        data['accessToken'] is! String ||
        data['refreshToken'] is! String ||
        data['refreshExpiresAt'] is! String) {
      throw const FormatException('Invalid session data');
    }
    final user = data['user'] as Map;
    final token = data['accessToken'] as String;
    final refresh = data['refreshToken'] as String;
    final refreshExpiry = DateTime.tryParse(data['refreshExpiresAt'] as String);
    final parts = token.split('.');
    if (parts.length != 3 ||
        refreshExpiry == null ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(refresh)) {
      throw const FormatException('Invalid session credentials');
    }
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (claims is! Map ||
        claims['sid'] is! String ||
        claims['exp'] is! int ||
        user['userId'] is! String ||
        user['email'] is! String ||
        user['fullName'] is! String ||
        user['userId'] != claims['sub'] ||
        user['email'] != claims['email']) {
      throw const FormatException('Invalid profile claims');
    }
    return ApiSession._(
      profile: LocalProfile(
        user['userId'] as String,
        user['fullName'] as String,
        user['email'] as String,
      ),
      accessToken: token,
      refreshToken: refresh,
      accessExpiresAt: DateTime.fromMillisecondsSinceEpoch(
        (claims['exp'] as int) * 1000,
        isUtc: true,
      ),
      refreshExpiresAt: refreshExpiry,
      sessionId: claims['sid'] as String,
    );
  }

  String encode() => jsonEncode({
    'user': {
      'userId': profile.id,
      'email': profile.email,
      'fullName': profile.name,
    },
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'refreshExpiresAt': refreshExpiresAt.toUtc().toIso8601String(),
  });
}
