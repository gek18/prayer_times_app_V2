import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../services/prayer_calculation.dart';
import '../services/prayer_sync_lock.dart';
import '../services/notification_service.dart'
    show kPrayerVoiceKey, kPreFajrReminderEnabled, kSunriseReminderEnabled;
import '../audio/audio_catalog.dart';

enum SettingsPersistenceOutcome {
  saved,
  notStarted,
  failed,
  partial,
  indeterminate
}

final prayerCalculationSettingsRepositoryProvider =
    Provider<PrayerCalculationSettingsRepository>(
  (ref) => PrayerCalculationSettingsRepository(),
);

class StoredAppSettings {
  const StoredAppSettings(this.voice, this.preFajrReminder, this.calculation,
      {this.sunriseReminder = true});

  final String voice;
  final bool preFajrReminder;
  final bool sunriseReminder;
  final PrayerCalculationPreferences calculation;
}

class SettingsPersistenceFailure implements Exception {
  const SettingsPersistenceFailure(this.outcome,
      {this.synchronizationFailed = false});

  final SettingsPersistenceOutcome outcome;
  final bool synchronizationFailed;
}

class PrayerCalculationSettingsRepository {
  PrayerCalculationSettingsRepository({PrayerSyncLock? syncLock})
      : _syncLock = syncLock ?? PrayerSyncLock();

  static const key = 'prayer_calculation_preferences_v1';
  final PrayerSyncLock _syncLock;

  Future<StoredAppSettings> loadAppSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return _appSettingsFrom(prefs);
  }

  StoredAppSettings _appSettingsFrom(SharedPreferences prefs) =>
      StoredAppSettings(
        prefs.getString(kPrayerVoiceKey) ?? AudioCatalog.defaultAdhanId,
        prefs.getBool(kPreFajrReminderEnabled) ?? true,
        loadFrom(prefs),
        sunriseReminder: prefs.getBool(kSunriseReminderEnabled) ?? true,
      );

  Map<String, Object?> _storedValues(SharedPreferences prefs) => {
        kPrayerVoiceKey: prefs.get(kPrayerVoiceKey),
        kPreFajrReminderEnabled: prefs.get(kPreFajrReminderEnabled),
        kSunriseReminderEnabled: prefs.get(kSunriseReminderEnabled),
        key: prefs.get(key),
      };

  Future<void> saveAdhan(String id) {
    if (AudioCatalog.adhanById(id) == null) throw ArgumentError.value(id, 'id');
    return _writeOne(kPrayerVoiceKey, (_) => id);
  }

  Future<void> savePreFajr(bool enabled) =>
      _writeOne(kPreFajrReminderEnabled, (_) => enabled);

  Future<void> saveSunrise(bool enabled) =>
      _writeOne(kSunriseReminderEnabled, (_) => enabled);

  Future<void> saveAsr(AsrSchool school) =>
      _patchCalculation('asrSchool', school.name);

  Future<void> saveLatitude(LatitudeRule? rule) =>
      _patchCalculation('latitudeRuleOverride', rule?.name);

  Future<void> saveOffsets(Map<PrayerEvent, int> offsets) {
    if (offsets.values.any((value) => value.abs() > 180)) {
      throw ArgumentError.value(offsets, 'offsets');
    }
    return _patchCalculation('minuteOffsets',
        {for (final entry in offsets.entries) entry.key.name: entry.value});
  }

  // Merge into the latest stored JSON under the same lock as background sync.
  // Preserve the method, unrelated fields and keys from newer versions.
  Future<void> _patchCalculation(String field, Object? value) =>
      _writeOne(key, (previous) {
        final json = previous == null
            ? <String, dynamic>{}
            : jsonDecode(previous as String) as Map<String, dynamic>;
        json[field] = value;
        return jsonEncode(json);
      });

  Future<void> _writeOne(String field, Object Function(Object?) update) =>
      _syncLock.withLock(() async {
        late SharedPreferences prefs;
        late Object? previous;
        late Object next;
        try {
          prefs = await SharedPreferences.getInstance();
          await prefs.reload();
          previous = prefs.get(field);
          next = update(previous);
          if (previous != null && previous.runtimeType != next.runtimeType) {
            throw StateError('Unexpected stored preference type');
          }
        } catch (_) {
          throw const SettingsPersistenceFailure(
              SettingsPersistenceOutcome.notStarted);
        }
        if (previous == next) return;
        Future<bool> write(Object? value) {
          if (value == null) return prefs.remove(field);
          if (value is bool) return prefs.setBool(field, value);
          return prefs.setString(field, value as String);
        }

        var accepted = false;
        try {
          accepted = await write(next);
        } catch (_) {
          // The platform can reject a write after storage has changed.
        }
        try {
          await prefs.reload();
          final observed = prefs.get(field);
          if (accepted && observed == next) return;
          if (observed == next) {
            try {
              await write(previous);
            } catch (_) {
              // Only the verified read below establishes rollback.
            }
            await prefs.reload();
          }
          if (prefs.get(field) == previous) {
            throw const SettingsPersistenceFailure(
                SettingsPersistenceOutcome.failed);
          }
        } on SettingsPersistenceFailure {
          rethrow;
        } catch (_) {
          // An unreadable result is not evidence of a successful rollback.
        }
        throw const SettingsPersistenceFailure(
            SettingsPersistenceOutcome.indeterminate);
      });

  /// Called inside the view model's settings boundary. This is a sequence of
  /// writes, not a transaction. A rejected response never counts as success,
  /// even if a later platform read observes the intended value.
  Future<void> saveAppSettings({
    String? voice,
    bool? sunriseReminder,
    required bool preFajrReminder,
    required PrayerCalculationPreferences calculation,
  }) =>
      _syncLock.withLock(() => _saveAppSettingsLocked(
            voice: voice,
            sunriseReminder: sunriseReminder,
            preFajrReminder: preFajrReminder,
            calculation: calculation,
          ));

  Future<void> _saveAppSettingsLocked({
    required String? voice,
    required bool? sunriseReminder,
    required bool preFajrReminder,
    required PrayerCalculationPreferences calculation,
  }) async {
    late SharedPreferences prefs;
    late Map<String, Object?> before;
    late Map<String, Object> intended;
    try {
      prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final current = _appSettingsFrom(prefs);
      before = _storedValues(prefs);
      intended = {
        if (voice != null) kPrayerVoiceKey: voice,
        kPreFajrReminderEnabled: preFajrReminder,
        if (sunriseReminder != null &&
            sunriseReminder != current.sunriseReminder)
          kSunriseReminderEnabled: sunriseReminder,
        key: _encode(PrayerCalculationPreferences(
          methodOverride: current.calculation.methodOverride,
          asrSchool: calculation.asrSchool,
          latitudeRuleOverride: calculation.latitudeRuleOverride,
          minuteOffsets: calculation.minuteOffsets,
        )),
      };
    } catch (_) {
      throw const SettingsPersistenceFailure(
          SettingsPersistenceOutcome.notStarted);
    }

    var accepted = true;
    try {
      for (final entry in intended.entries) {
        final value = entry.value;
        final wrote = value is bool
            ? await prefs.setBool(entry.key, value)
            : await prefs.setString(entry.key, value as String);
        if (!wrote) {
          accepted = false;
          break;
        }
      }
    } catch (_) {
      accepted = false;
    }

    // reload fetches host storage; getters alone would read the optimistic
    // Dart cache. This does not promise crash-safe disk durability.
    try {
      await prefs.reload();
      _appSettingsFrom(prefs); // Validate types before allowing reconciliation.
      final observed = _storedValues(prefs);
      if (accepted &&
          intended.entries.every((e) => observed[e.key] == e.value)) {
        return;
      }
      final unchanged = before.entries.every((e) => observed[e.key] == e.value);
      throw SettingsPersistenceFailure(unchanged
          ? SettingsPersistenceOutcome.failed
          : SettingsPersistenceOutcome.partial);
    } on SettingsPersistenceFailure {
      rethrow;
    } catch (_) {
      throw const SettingsPersistenceFailure(
          SettingsPersistenceOutcome.indeterminate);
    }
  }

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

  Future<void> save(PrayerCalculationPreferences settings) =>
      saveVerified(settings);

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
    var acceptedWrite = false;
    try {
      final didWrite = await prefs.setString(key, encoded);
      acceptedWrite = didWrite;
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
      if (observed == encoded && acceptedWrite) return;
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
