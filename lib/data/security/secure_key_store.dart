import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores sensitive API keys in macOS Keychain via `flutter_secure_storage`,
/// with a graceful fallback to `SharedPreferences` for unsigned debug/test runs.
class SecureKeyStore {
  SecureKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _prefix = 'dontchat_apikey_';

  Future<String?> readApiKey(String providerId) async {
    final key = '$_prefix$providerId';
    try {
      final value = await _storage.read(key: key);
      if (value != null) return value;
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeApiKey(String providerId, String apiKey) async {
    final key = '$_prefix$providerId';
    try {
      if (apiKey.isEmpty) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: apiKey);
      }
      return;
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      if (apiKey.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, apiKey);
      }
    } catch (_) {}
  }
}
