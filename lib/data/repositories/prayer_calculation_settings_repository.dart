import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/prayer_calculation.dart';

class PrayerCalculationSettingsRepository {
  static const key = 'prayer_calculation_preferences_v1';

  Future<PrayerCalculationPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return loadFrom(prefs);
  }

  PrayerCalculationPreferences loadFrom(SharedPreferences prefs) {
    final raw = prefs.getString(key);
    if (raw == null) return const PrayerCalculationPreferences();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      T? enumValue<T extends Enum>(List<T> values, Object? name) {
        for (final value in values) {
          if (value.name == name) return value;
        }
        return null;
      }

      final offsetJson = json['minuteOffsets'];
      final offsets = <PrayerEvent, int>{};
      if (offsetJson is Map<String, dynamic>) {
        for (final entry in offsetJson.entries) {
          final prayer = enumValue(PrayerEvent.values, entry.key);
          final minutes = entry.value;
          if (prayer != null && minutes is int && minutes.abs() <= 180) {
            offsets[prayer] = minutes;
          }
        }
      }
      return PrayerCalculationPreferences(
        methodOverride: enumValue(PrayerMethod.values, json['methodOverride']),
        asrSchool: enumValue(AsrSchool.values, json['asrSchool']) ??
            AsrSchool.standard,
        latitudeRuleOverride:
            enumValue(LatitudeRule.values, json['latitudeRuleOverride']),
        minuteOffsets: Map.unmodifiable(offsets),
      );
    } catch (_) {
      return const PrayerCalculationPreferences();
    }
  }

  Future<void> save(PrayerCalculationPreferences settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      _encode(settings),
    );
  }

  /// Persists and reads back one calculation-settings value before reporting
  /// success. An uncertain store response is surfaced without claiming that
  /// the previous preference was restored.
  Future<void> saveVerified(PrayerCalculationPreferences settings) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      await prefs.reload();
    } catch (error) {
      throw CalculationSettingsPersistenceFailure(
        'preflight_read_failed',
        error,
      );
    }

    final previous = prefs.getString(key);
    final encoded = _encode(settings);
    Object? writeError;
    try {
      final didWrite = await prefs.setString(key, encoded);
      if (didWrite) {
        try {
          await prefs.reload();
          if (prefs.getString(key) == encoded) return;
          if (prefs.getString(key) == previous) {
            throw const CalculationSettingsPersistenceFailure(
              'write_not_verified',
            );
          }
        } catch (error) {
          if (error is CalculationSettingsPersistenceFailure) rethrow;
          writeError = error;
        }
      } else {
        writeError = const CalculationSettingsPersistenceFailure('write');
      }
    } catch (error) {
      if (error is CalculationSettingsPersistenceFailure &&
          error.code == 'write_not_verified') {
        rethrow;
      }
      writeError = error;
    }

    try {
      await prefs.reload();
      final observed = prefs.getString(key);
      if (observed == encoded) return;
      if (observed == previous) {
        throw CalculationSettingsPersistenceFailure(
          'write_not_verified',
          writeError,
        );
      }
    } catch (error) {
      if (error is CalculationSettingsPersistenceFailure) rethrow;
      writeError = error;
    }
    throw CalculationSettingsPersistenceFailure(
      'verification_indeterminate',
      writeError,
    );
  }

  String _encode(PrayerCalculationPreferences settings) => jsonEncode({
        'methodOverride': settings.methodOverride?.name,
        'asrSchool': settings.asrSchool.name,
        'latitudeRuleOverride': settings.latitudeRuleOverride?.name,
        'minuteOffsets': {
          for (final entry in settings.minuteOffsets.entries)
            entry.key.name: entry.value,
        },
      });
}

class CalculationSettingsPersistenceFailure implements Exception {
  const CalculationSettingsPersistenceFailure(this.code, [this.cause]);

  final String code;
  final Object? cause;

  @override
  String toString() => 'CalculationSettingsPersistenceFailure($code)';
}
