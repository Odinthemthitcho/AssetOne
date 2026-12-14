import 'package:web/web.dart' as web;
import 'local_storage.dart';

LocalStorage createStorage() => _WebStorage();

final class _WebStorage implements LocalStorage {
  @override
  Future<String?> read(String key) async =>
      web.window.localStorage.getItem('assetone.$key');
  @override
  Future<void> write(String key, String value) async =>
      web.window.localStorage.setItem('assetone.$key', value);

  @override
  Future<void> delete(String key) async =>
      web.window.localStorage.removeItem('assetone.$key');
}
