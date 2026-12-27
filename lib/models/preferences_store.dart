import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final preferencesStoreProvider = FutureProvider<PreferencesStore>((_) async {
  final prefs = await SharedPreferencesWithCache.create(
    cacheOptions: const SharedPreferencesWithCacheOptions(),
  );
  return PreferencesStore(prefs);
});

/// Single entry point for persistent preferences.
///
/// Writes are serialized so that rapid updates cannot persist an older value
/// after a newer one, regardless of which notifier triggered them.
class PreferencesStore {
  PreferencesStore(this._prefs);

  final SharedPreferencesWithCache _prefs;
  Future<void> _pendingWrite = Future<void>.value();

  T? get<T>(String key) {
    try {
      final value = _prefs.get(key);
      return value is T ? value : null;
    } catch (error) {
      debugPrint('Failed to read preference $key: $error');
      return null;
    }
  }

  List<String>? getStringList(String key) {
    try {
      return _prefs.getStringList(key);
    } catch (error) {
      debugPrint('Failed to read preference $key: $error');
      return null;
    }
  }

  Future<void> set<T>(String key, T value) {
    if (value == null) return remove(key);
    return _enqueue(key, () async {
      if (value is int) {
        await _prefs.setInt(key, value);
      } else if (value is bool) {
        await _prefs.setBool(key, value);
      } else if (value is String) {
        await _prefs.setString(key, value);
      } else if (value is double) {
        await _prefs.setDouble(key, value);
      } else {
        throw UnsupportedError('Type ${T.toString()} not supported');
      }
    });
  }

  Future<void> setStringList(String key, List<String> value) {
    return _enqueue(key, () async {
      await _prefs.setStringList(key, value);
    });
  }

  Future<void> remove(String key) {
    return _enqueue(key, () async {
      await _prefs.remove(key);
    });
  }

  Future<void> clear() {
    return _enqueue(null, () async {
      await _prefs.clear();
    });
  }

  /// Removes [key] when [value] is the default, otherwise stores it.
  Future<void> setOrRemove<T>(String key, T value, {required T defaultValue}) {
    return value == defaultValue ? remove(key) : set(key, value);
  }

  /// Completes when all writes queued so far have been processed.
  Future<void> get pendingWrite => _pendingWrite;

  Future<void> _enqueue(String? key, Future<void> Function() action) {
    _pendingWrite = _pendingWrite.then((_) async {
      try {
        await action();
      } catch (error) {
        debugPrint(
          'Failed to persist ${key == null ? 'preferences' : 'preference $key'}: '
          '$error',
        );
      }
    });
    return _pendingWrite;
  }
}
