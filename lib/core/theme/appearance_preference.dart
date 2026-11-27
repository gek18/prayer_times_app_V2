import 'package:shared_preferences/shared_preferences.dart';

/// Stable storage strings are independent of enum names and system brightness.
enum AppearancePreference {
  dark('dark'),
  light('light'),
  system('system');

  const AppearancePreference(this.storageValue);
  final String storageValue;

  static AppearancePreference? decode(Object? raw) => switch (raw) {
        'dark' => dark,
        'light' => light,
        'system' => system,
        _ => null,
      };
}

abstract interface class AppearanceStore {
  Future<Object?> read();
  Future<bool> write(AppearancePreference preference);
}

/// Only this independent key is written; prayer settings are never involved.
class SharedPreferencesAppearanceStore implements AppearanceStore {
  static const key = 'appearance_preference_v1';

  @override
  Future<Object?> read() async {
    final prefs = await SharedPreferences.getInstance();
    // A failed SharedPreferences write can leave an optimistic cached value.
    await prefs.reload();
    return prefs.get(key);
  }

  @override
  Future<bool> write(AppearancePreference preference) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(key, preference.storageValue);
  }
}
