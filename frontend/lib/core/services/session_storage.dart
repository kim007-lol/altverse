import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Serializes migration and session writes so logout cannot race a late write.
class SessionStorage {
  SessionStorage._();

  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static Future<void>? _pending;

  static Future<T> _run<T>(Future<T> Function() action) {
    final previous = _pending;
    final operation = previous == null ? action() : previous.then((_) => action());
    late final Future<void> tail;
    void finish() {
      if (identical(_pending, tail)) _pending = null;
    }
    tail = operation.then<void>((_) => finish(), onError: (Object _, StackTrace _) => finish());
    _pending = tail;
    return operation;
  }

  static Future<String?> read(String key) => _run(() async {
    final value = await _secure.read(key: key);
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(key);
    if (legacy == null) return value;
    if (value == null) await _secure.write(key: key, value: legacy);
    await prefs.remove(key);
    return value ?? legacy;
  });

  static Future<void> write(String key, String? value) => _run(() async {
    if (value == null) {
      await _secure.delete(key: key);
    } else {
      await _secure.write(key: key, value: value);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  });

  static Future<void> clear() => _run(() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in ['auth_token', 'refresh_token', 'auth_user']) {
      await prefs.remove(key);
      await _secure.delete(key: key);
    }
  });
}
