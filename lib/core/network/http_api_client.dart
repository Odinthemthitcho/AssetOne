
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'api_config.dart';
import 'api_exception.dart';

typedef AccessTokenProvider = Future<String?> Function();
typedef UnauthorizedHandler = Future<void> Function();

class HttpApiClient implements ApiClient {
  HttpApiClient({
    http.Client? client,
    AccessTokenProvider? accessTokenProvider,
    UnauthorizedHandler? onUnauthorized,
  })  : _client = client ?? http.Client(),
        _accessTokenProvider = accessTokenProvider,
        _onUnauthorized = onUnauthorized;

  final http.Client _client;
  final AccessTokenProvider? _accessTokenProvider;
  final UnauthorizedHandler? _onUnauthorized;

  Uri _buildUri(String path, [Map<String, String>? query]) {
    final normalizedPath =
        path.startsWith('/') ? path.substring(1) : path;

    final uri = Uri.parse(ApiConfig.baseUrl).resolve(normalizedPath);

    return query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);
  }

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

  Future<Map<String, Object?>> _send(
    Future<http.Response> Function(Map<String, String>) request, {
    bool requiresAuth = false,
  }) async {
    try {
      final token = requiresAuth
          ? await _accessTokenProvider?.call()
          : null;

      final headers = <String, String>{..._headers};

      if (token != null && token.trim().isNotEmpty) {
        headers['Authorization'] = 'Bearer ${token.trim()}';
      }

      final response =
          await request(headers).timeout(ApiConfig.receiveTimeout);

      final rawBody = response.body;
      final contentType =
          response.headers['content-type'] ?? 'unknown';

      Object? body;

      if (rawBody.trim().isNotEmpty) {
        try {
          body = jsonDecode(rawBody);
        } on FormatException {
          throw ApiException(
            'Backend returned non-JSON response. '
            'HTTP ${response.statusCode}, '
            'Content-Type: $contentType',
            statusCode: response.statusCode,
          );
        }
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        if (response.statusCode == 401 && requiresAuth) {
          await _onUnauthorized?.call();
        }

        String message = 'Request failed';

        if (body is Map) {
          message =
              (body['message'] ?? body['error'] ?? message)
                  .toString();
        }

        throw ApiException(
          message,
          statusCode: response.statusCode,
        );
      }

      if (body == null) {
        return <String, Object?>{};
      }

      if (body is Map) {
        return Map<String, Object?>.from(body);
      }

      throw ApiException(
        'API response must be a JSON object',
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        'Request timed out. Please check your connection.',
      );
    } on SocketException {
      throw const ApiException(
        'Cannot connect to AssetOne Backend.',
      );
    } on http.ClientException {
      throw const ApiException(
        'HTTP client connection failed.',
      );
    }
  }

  @override
  Future<Map<String, Object?>> get(
    String path, {
    Map<String, String>? query,
  }) {
    return _send(
      (headers) => _client.get(
        _buildUri(path, query),
        headers: headers,
      ),
      requiresAuth: true,
    );
  }

  @override
  Future<Map<String, Object?>> post(
    String path, {
    Map<String, Object?>? body,
  }) {
    return _send(
      (headers) => _client.post(
        _buildUri(path),
        headers: headers,
        body: jsonEncode(body ?? const <String, Object?>{}),
      ),
      requiresAuth: !path.startsWith('/api/auth/'),
    );
  }

  @override
  Future<Map<String, Object?>> patch(
    String path, {
    Map<String, Object?>? body,
  }) {
    return _send(
      (headers) => _client.patch(
        _buildUri(path),
        headers: headers,
        body: jsonEncode(body ?? const <String, Object?>{}),
      ),
      requiresAuth: true,
    );
  }

  @override
  Future<Map<String, Object?>> delete(String path) {
    return _send(
      (headers) => _client.delete(
        _buildUri(path),
        headers: headers,
      ),
      requiresAuth: true,
    );
  }

  void close() {
    _client.close();
  }
}
