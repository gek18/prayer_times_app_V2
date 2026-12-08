import 'dart:convert';

import 'audio_catalog.dart';

/// Pure, dormant migration planner for AUDIO-05.
///
/// It only transforms audio preference values supplied by the caller. It does
/// not read or write SharedPreferences and cannot reschedule notifications.
class AudioPreferenceMigration {
  AudioPreferenceMigration._();

  static const currentVersion = 1;
  static const versionPreferenceKey = 'audio_catalog_migration_version';
  static const journalPreferenceKey = 'audio_catalog_migration_journal';
  static const legacyAdhanFiles = <String, String>{
    'yasir.mp3': AudioCatalog.defaultAdhanId,
    'naseer.mp3': AudioCatalog.defaultAdhanId,
    'mishary.mp3': AudioCatalog.defaultAdhanId,
    'abdulbasit.mp3': AudioCatalog.defaultAdhanId,
    'mekkah.mp3': AudioCatalog.defaultAdhanId,
  };
  static const _preservedSpecialValues = {'silent', 'none', 'disabled'};
  static const _shortNotificationValues = {
    'notification',
    'notification.mp3',
    'notification.caf',
    AudioCatalog.shortNotificationId,
  };

  /// Converts one global or per-prayer selection to a stable catalog ID.
  /// Missing/malformed and obsolete values use the approved default. Explicit
  /// non-adhan choices and already-current identifiers are retained.
  static String migrateSelection(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      return AudioCatalog.defaultAdhanId;
    }
    final normalized = value.trim().toLowerCase();
    if (AudioCatalog.identifiers.contains(normalized)) return normalized;
    if (_preservedSpecialValues.contains(normalized)) return normalized;
    if (_shortNotificationValues.contains(normalized)) {
      return AudioCatalog.shortNotificationId;
    }
    return legacyAdhanFiles[normalized] ?? AudioCatalog.defaultAdhanId;
  }

  /// Returns a migrated preference snapshot while retaining every unrelated
  /// key and value. Call only as part of the explicit AUDIO-05 migration.
  static Map<String, Object?> migratePreferenceSnapshot(
    Map<String, Object?> snapshot, {
    String voiceKey = 'prayer_voice_key',
  }) =>
      Map.unmodifiable({
        ...snapshot,
        voiceKey: migrateSelection(snapshot[voiceKey]),
      });

  static AudioPreferenceMigrationJournal createJournal(Object? sourceValue) =>
      AudioPreferenceMigrationJournal(
        sourceValue: sourceValue,
        targetId: migrateSelection(sourceValue),
      );

  /// Resumes an interrupted migration without replacing a valid choice that
  /// was saved after the journal was written.
  static String recoveryTarget({
    required Object? currentValue,
    required AudioPreferenceMigrationJournal journal,
  }) {
    if (isCurrentSelection(currentValue) && currentValue != journal.targetId) {
      return currentValue! as String;
    }
    return isCurrentSelection(journal.targetId)
        ? journal.targetId
        : AudioCatalog.defaultAdhanId;
  }

  static bool isCurrentSelection(Object? value) =>
      value is String &&
      (AudioCatalog.identifiers.contains(value) || isSilentChoice(value));

  static bool isSilentChoice(String value) =>
      _preservedSpecialValues.contains(value.toLowerCase());

  /// Migrates existing per-prayer selections independently without mutating
  /// the caller's map. Unknown prayer keys are preserved for forward safety.
  static Map<String, String> migratePrayerSelections(
    Map<String, Object?> selections,
  ) =>
      Map.unmodifiable({
        for (final entry in selections.entries)
          entry.key: migrateSelection(entry.value),
      });
}

class AudioPreferenceMigrationJournal {
  const AudioPreferenceMigrationJournal({
    required this.sourceValue,
    required this.targetId,
  });

  final Object? sourceValue;
  final String targetId;

  String encode() => jsonEncode({
        'version': AudioPreferenceMigration.currentVersion,
        'sourceValue': sourceValue,
        'targetId': targetId,
      });

  static AudioPreferenceMigrationJournal? decode(Object? value) {
    if (value is! String) return null;
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != AudioPreferenceMigration.currentVersion ||
          decoded['targetId'] is! String) {
        return null;
      }
      return AudioPreferenceMigrationJournal(
        sourceValue: decoded['sourceValue'],
        targetId: decoded['targetId'] as String,
      );
    } on FormatException {
      return null;
    }
  }
}
