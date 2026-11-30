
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
    this._accessTokenProvider,
    this._onUnauthorized,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final AccessTokenProvider? _accessTokenProvider;
  final UnauthorizedHandler? _onUnauthorized;

  /// Build API URL.
  Uri _buildUri(String path, [Map<String, String>? query]) {
    final normalizedPath =
        path.startsWith('/') ? path.substring(1) : path;

    final uri = Uri.parse(ApiConfig.baseUrl).resolve(normalizedPath);

    if (query == null || query.isEmpty) {
      return uri;
    }

    return uri.replace(queryParameters: query);
  }

  /// Build request headers and attach JWT when required.
  Future<Map<String, String>> _buildHeaders({
    required bool authenticated,
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };

    if (authenticated && _accessTokenProvider != null) {
      final token = await _accessTokenProvider();

      if (token != null && token.trim().isNotEmpty) {
        headers['Authorization'] = 'Bearer ${token.trim()}';
      }
    }

    return headers;
  }

  /// Send HTTP request and handle response.
  Future<Map<String, Object?>> _send(
    Future<http.Response> Function(Map<String, String> headers) request, {
    required bool authenticated,
  }) async {
    try {
      final headers = await _buildHeaders(
        authenticated: authenticated,
      );

      final response = await request(headers).timeout(
        ApiConfig.receiveTimeout,
      );

      final rawBody = response.body;
      final contentType =
          response.headers['content-type'] ?? 'unknown';

      // Never log response bodies because login responses contain JWT.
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
            'HTTP ${response.statusCode}',
            statusCode: response.statusCode,
          );
        }
      }

      // Handle HTTP errors.
      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        if (response.statusCode == 401 && authenticated) {
          try {
            await _onUnauthorized?.call();
          } catch (error, stackTrace) {
            developer.log(
              'Failed to clear unauthorized session',
              error: error,
              stackTrace: stackTrace,
              name: 'AssetOne API',
            );
          }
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
    } on FormatException {
      throw const ApiException(
        'Invalid JSON response from server.',
      );
    }
  }

  @override
  Future<Map<String, Object?>> get(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
  }) {
    return _send(
      (headers) => _client.get(
        _buildUri(path, query),
        headers: headers,
      ),
      authenticated: authenticated,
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
      authenticated: authenticated,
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
      authenticated: authenticated,
    );
  }

  @override
  Future<Map<String, Object?>> delete(
    String path, {
    bool authenticated = true,
  }) {
    return _send(
      (headers) => _client.delete(
        _buildUri(path),
        headers: headers,
      ),
      authenticated: authenticated,
    );
  }

  /// Close HTTP client.
  void close() {
    _client.close();
  }
}
