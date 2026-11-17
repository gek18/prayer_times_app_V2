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
      jsonEncode({
        'methodOverride': settings.methodOverride?.name,
        'asrSchool': settings.asrSchool.name,
        'latitudeRuleOverride': settings.latitudeRuleOverride?.name,
        'minuteOffsets': {
          for (final entry in settings.minuteOffsets.entries)
            entry.key.name: entry.value,
        },
      }),
    );
  }
}
