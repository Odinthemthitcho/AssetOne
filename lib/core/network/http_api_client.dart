import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'api_config.dart';
import 'api_exception.dart';

typedef AccessTokenProvider = Future<String?> Function();
typedef UnauthorizedHandler = Future<void> Function(String rejectedToken);

class HttpApiClient implements ApiClient, EventStreamApiClient {
  HttpApiClient({
    http.Client? client,
    this.baseUrl,
    this.accessTokenProvider,
    this.currentAccessToken,
    this.onUnauthorized,
    this.requireHttps = false,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String? baseUrl;
  final AccessTokenProvider? accessTokenProvider;
  final String? Function()? currentAccessToken;
  final UnauthorizedHandler? onUnauthorized;
  final bool requireHttps;

  Uri _buildUri(String path, [Map<String, String>? query]) {
    final normalizedPath = path.startsWith('/') ? path.substring(1) : path;

    final url = baseUrl ?? ApiConfig.baseUrl;
    final base = Uri.tryParse(url.endsWith('/') ? url : '$url/');
    if (base == null ||
        base.host.isEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        !['http', 'https'].contains(base.scheme) ||
        base.userInfo.isNotEmpty) {
      throw const ApiException('Chưa cấu hình địa chỉ API hợp lệ.');
    }
    if (requireHttps && base.scheme != 'https') {
      throw const ApiException('Máy chủ AssetOne cần địa chỉ HTTPS.');
    }
    final uri = base.resolve(normalizedPath);
    if (uri.origin != base.origin) {
      throw const ApiException('Địa chỉ API không hợp lệ.');
    }

    final finalUri = query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);

    return finalUri;
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  Future<Map<String, Object?>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? requestBody,
    bool requiresAuth = false,
  }) async {
    try {
      final headers = <String, String>{..._headers};
      String? token;
      if (requiresAuth) {
        token = (await accessTokenProvider?.call())?.trim();
        if (token == null || token.isEmpty) {
          throw const ApiException('Vui lòng đăng nhập lại.', statusCode: 401);
        }
        headers['Authorization'] = 'Bearer $token';
      }

      final request = http.Request(method, _buildUri(path, query))
        ..followRedirects = false
        ..headers.addAll(headers);
      if (requestBody != null) request.body = jsonEncode(requestBody);
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(ApiConfig.receiveTimeout);
      if (response.statusCode == 401 && token != null) {
        await _rejectCurrentToken(token);
      }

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
        String message = 'Không thể hoàn tất yêu cầu. Hãy thử lại.';
        final code = body is Map ? body['code'] : null;

        if (body is Map) {
          message = (body['message'] ?? body['error'] ?? message).toString();
        }

        throw ApiException(
          message,
          statusCode: response.statusCode,
          code: code is String ? code : null,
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
      throw const ApiException('Máy chủ phản hồi quá chậm. Hãy thử lại.');
    } on SocketException {
      throw const ApiException('Không kết nối được máy chủ AssetOne.');
    } on http.ClientException {
      throw const ApiException(
        'Không thể kết nối API. Kiểm tra mạng và địa chỉ máy chủ.',
      );
    } on FormatException {
      throw const ApiException('Phản hồi máy chủ không hợp lệ.');
    }
  }

  Future<void> _rejectCurrentToken(String rejected) async {
    final handler = onUnauthorized;
    if (handler == null) return;
    final peek = currentAccessToken;
    final active = peek == null ? await accessTokenProvider?.call() : peek();
    if (active?.trim() == rejected) await handler(rejected);
  }

  @override
  Future<Map<String, Object?>> get(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
  }) {
    return _send('GET', path, query: query, requiresAuth: authenticated);
  }

  @override
  Future<Map<String, Object?>> post(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) {
    return _send(
      'POST',
      path,
      requestBody: body ?? const <String, Object?>{},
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
      'PATCH',
      path,
      requestBody: body ?? const <String, Object?>{},
      requiresAuth: authenticated,
    );
  }

  @override
  Future<Map<String, Object?>> delete(
    String path, {
    bool authenticated = true,
  }) {
    return _send('DELETE', path, requiresAuth: authenticated);
  }

  @override
  Stream<Map<String, Object?>> getEvents(
    String path, {
    required Map<String, String> query,
  }) async* {
    final abort = Completer<void>();
    try {
      final token = await accessTokenProvider?.call();
      if (token == null || token.isEmpty) {
        throw const ApiException('Vui lòng đăng nhập lại.', statusCode: 401);
      }
      final request = http.AbortableRequest(
        'GET',
        _buildUri(path, query),
        abortTrigger: abort.future,
      )..followRedirects = false;
      request.headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'text/event-stream',
      });
      final response = await _client
          .send(request)
          .timeout(ApiConfig.receiveTimeout);
      if (response.statusCode == 401) await _rejectCurrentToken(token);
      if (response.statusCode != 200) {
        final error = await http.Response.fromStream(
          response,
        ).timeout(ApiConfig.receiveTimeout);
        final decoded = jsonDecode(error.body);
        throw ApiException(
          decoded is Map && decoded['message'] is String
              ? decoded['message'] as String
              : 'Luồng báo giá tạm thời không khả dụng.',
          statusCode: response.statusCode,
        );
      }
      if (response.headers['content-type']?.startsWith('text/event-stream') !=
          true) {
        throw const ApiException('Máy chủ không cung cấp luồng giá trực tiếp.');
      }
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 25));
      await for (final line in lines) {
        if (!line.startsWith('data: ')) continue;
        final data = jsonDecode(line.substring('data: '.length));
        if (data is Map<String, Object?>) yield data;
      }
    } on TimeoutException {
      throw const ApiException('Kết nối báo giá bị gián đoạn.');
    } on http.ClientException {
      throw const ApiException(
        'Không kết nối được luồng báo giá. Kiểm tra mạng.',
      );
    } on SocketException {
      throw const ApiException('Mất kết nối với luồng báo giá.');
    } on FormatException {
      throw const ApiException('Dữ liệu báo giá không hợp lệ.');
    } finally {
      abort.complete();
    }
  }

  void close() {
    _client.close();
  }
}
