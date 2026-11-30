import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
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
    this.accessTokenProvider,
    this.onUnauthorized,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final AccessTokenProvider? accessTokenProvider;
  final UnauthorizedHandler? onUnauthorized;

  Uri _buildUri(String path, [Map<String, String>? query]) {
    final normalizedPath = path.startsWith('/') ? path.substring(1) : path;

    final uri = Uri.parse(ApiConfig.baseUrl).resolve(normalizedPath);

    final finalUri = query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);

    developer.log('Request URL: $finalUri', name: 'AssetOne API');

    return finalUri;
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
      final headers = <String, String>{..._headers};

      // Attach JWT for authenticated requests.
      if (requiresAuth) {
        final token = await accessTokenProvider?.call();

        if (token != null && token.trim().isNotEmpty) {
          headers['Authorization'] = 'Bearer ${token.trim()}';
        }
      }

      final response = await request(headers).timeout(ApiConfig.receiveTimeout);

      final rawBody = response.body;
      final contentType = response.headers['content-type'] ?? 'unknown';

      // Safe diagnostic: never log tokens, passwords or response body.
      developer.log(
        'HTTP ${response.statusCode}'
        ' | Content-Type: $contentType'
        ' | Body length: ${rawBody.length}',
        name: 'AssetOne API',
      );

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

      // Handle HTTP errors.
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode == 401 && requiresAuth) {
          try {
            await onUnauthorized?.call();
          } catch (error, stackTrace) {
            developer.log(
              'Unauthorized handler failed',
              name: 'AssetOne API',
              error: error,
              stackTrace: stackTrace,
            );
          }
        }

        String message = 'Request failed';

        if (body is Map) {
          message = (body['message'] ?? body['error'] ?? message).toString();
        }

        throw ApiException(message, statusCode: response.statusCode);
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
      throw const ApiException('Cannot connect to AssetOne Backend.');
    } on http.ClientException {
      throw const ApiException('HTTP client connection failed.');
    } on FormatException {
      throw const ApiException('Invalid JSON response from server.');
    }
  }

  @override
  Future<Map<String, Object?>> get(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
  }) {
    return _send(
      (headers) => _client.get(_buildUri(path, query), headers: headers),
      requiresAuth: authenticated,
    );
  }

  @override
  Future<Map<String, Object?>> post(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) {
    return _send(
      (headers) => _client.post(
        _buildUri(path),
        headers: headers,
        body: jsonEncode(body ?? const <String, Object?>{}),
      ),
      requiresAuth: authenticated,
    );
  }

  @override
  Future<Map<String, Object?>> patch(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) {
    return _send(
      (headers) => _client.patch(
        _buildUri(path),
        headers: headers,
        body: jsonEncode(body ?? const <String, Object?>{}),
      ),
      requiresAuth: authenticated,
    );
  }

  @override
  Future<Map<String, Object?>> delete(
    String path, {
    bool authenticated = true,
  }) {
    return _send(
      (headers) => _client.delete(_buildUri(path), headers: headers),
      requiresAuth: authenticated,
    );
  }

  void close() {
    _client.close();
  }
}
