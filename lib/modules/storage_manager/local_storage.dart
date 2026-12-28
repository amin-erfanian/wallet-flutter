// Replacement for window.localStorage (modules/storage-manager + direct uses).
// Same key names and string values as the Vue app, synchronous reads like
// localStorage.getItem. Must be initialised once before runApp.
//
// 'token' and 'premium-token' are kept in flutter_secure_storage (encrypted);
// everything else in shared_preferences. Neither ever expires.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalStorage {
  LocalStorage._(this._prefs, this._secureCache);

  static const Set<String> secureKeys = {'token', 'premium-token'};
  static const _secure = FlutterSecureStorage();

  final SharedPreferences _prefs;
  final Map<String, String> _secureCache;

  static LocalStorage? _instance;
  static LocalStorage get instance {
    final i = _instance;
    if (i == null) throw StateError('LocalStorage.init() was not awaited');
    return i;
  }

  static void resetForTesting() => _instance = null;

  static Future<LocalStorage> init() async {
    if (_instance != null) return _instance!;
    final prefs = await SharedPreferences.getInstance();
    final cache = <String, String>{};
    for (final key in secureKeys) {
      try {
        final value = await _secure.read(key: key);
        if (value != null) cache[key] = value;
      } catch (_) {
        // Keystore problems (e.g. restored backup on a new device): treat as logged out.
      }
    }
    return _instance = LocalStorage._(prefs, cache);
  }

  String? getItem(String key) =>
      secureKeys.contains(key) ? _secureCache[key] : _prefs.getString(key);

  /// localStorage stringifies everything; so does this (null -> 'null').
  void setItem(String key, Object? value) {
    final str = value?.toString() ?? 'null';
    if (secureKeys.contains(key)) {
      _secureCache[key] = str;
      _secure.write(key: key, value: str);
    } else {
      _prefs.setString(key, str);
    }
  }

  void removeItem(String key) {
    if (secureKeys.contains(key)) {
      _secureCache.remove(key);
      _secure.delete(key: key);
    } else {
      _prefs.remove(key);
    }
  }

  /// Saves many values and waits until they are written (the legacy import).
  Future<void> importAll(Map<String, String> values) async {
    for (final MapEntry(:key, :value) in values.entries) {
      if (secureKeys.contains(key)) {
        _secureCache[key] = value;
        try {
          await _secure.write(key: key, value: value);
        } catch (_) {
          // Keystore problems: logged in until the app restarts
        }
      } else if (!await _prefs.setString(key, value)) {
        throw StateError('Could not save the preferences');
      }
    }
  }

  /// localStorage.clear(): every key, including the tokens.
  Future<void> clear() async {
    _secureCache.clear();
    for (final key in secureKeys) {
      try {
        await _secure.delete(key: key);
      } catch (_) {}
    }
    await _prefs.clear();
  }

  /// A token value that the JS code treated as "no token".
  static bool isValidToken(String? value) =>
      value != null && value.isNotEmpty && value != 'null' && value != 'undefined';
}

LocalStorage get localStorage => LocalStorage.instance;
