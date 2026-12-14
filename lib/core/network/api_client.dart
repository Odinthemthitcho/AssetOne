abstract interface class ApiClient {
  Future<Map<String, Object?>> get(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
  });

  Future<Map<String, Object?>> post(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  });

  Future<Map<String, Object?>> patch(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  });

  Future<Map<String, Object?>> delete(String path, {bool authenticated = true});
}

/// Reads authenticated server-sent events through the existing API connection.
abstract interface class EventStreamApiClient {
  Stream<Map<String, Object?>> getEvents(
    String path, {
    required Map<String, String> query,
  });
}
