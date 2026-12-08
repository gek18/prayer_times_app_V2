import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/audio/audio_preference_migration.dart';
import 'package:prayer_times_app/l10n/app_localizations_ar.dart';
import 'package:prayer_times_app/l10n/app_localizations_en.dart';

void main() {
  group('AUDIO-04 catalog', () {
    test('identifiers are unique and platform candidates are complete', () {
      final ids = AudioCatalog.entries.map((entry) => entry.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      expect(AudioCatalog.identifiers, hasLength(6));
      expect(AudioCatalog.all, hasLength(6));
      expect(AudioCatalog.defaultAdhanId, AudioCatalog.madinahId);
      for (final entry in AudioCatalog.entries) {
        expect(entry.androidResource, isNotEmpty);
        expect(entry.iosNotificationResource, endsWith('_ima4.caf'));
        expect(entry.attributionId, isNotEmpty);
      }
      expect(AudioCatalog.shortNotification.androidResource,
          'notification_pixabay_410276.mp3');
      expect(AudioCatalog.shortNotification.iosNotificationResource,
          'notification_pixabay_410276_ima4.caf');
      expect(AudioCatalog.entries.map((entry) => entry.arabicName), [
        'أذان المدينة المنورة',
        'أحمد عبد الله بصراوي',
        'توفيق عبد الحفيظ خوج',
        'عبد العزيز أسعد ريس',
        'عبد الله أسعد ريس',
      ]);

      for (final id in AudioCatalog.identifiers) {
        expect(AudioCatalog.byId(id)?.id, id);
      }
      expect(
        AudioCatalog.all.map((entry) => entry.androidChannelId).toSet(),
        hasLength(6),
      );
      expect(AudioCatalog.all.map((entry) => entry.androidRawResourceName), [
        'madinah',
        'basrawi',
        'khawaj',
        'aziz_rais',
        'abdullah_rais',
        'notification_pixabay_410276',
      ]);
      expect(AudioCatalog.byId('unknown_audio_id'), isNull);
      expect(AudioCatalog.adhanById(AudioCatalog.shortNotificationId), isNull);
      expect(
        AudioCatalog.functionalNotificationById(
                AudioCatalog.shortNotificationId)
            ?.id,
        AudioCatalog.shortNotificationId,
      );
      expect(AudioCatalog.functionalNotificationById(AudioCatalog.madinahId),
          isNull);
    });

    test('all approved names resolve in each supported locale', () {
      final locales = [AppLocalizationsEn(), AppLocalizationsAr()];
      for (final l10n in locales) {
        final names = AudioCatalog.entries
            .map((entry) => entry.displayName(l10n))
            .toSet();
        expect(names, hasLength(5));
      }
      expect(AudioCatalog.entries.first.displayName(AppLocalizationsAr()),
          'أذان المدينة المنورة');
    });
  });

  group('AUDIO-04 preference migration planner', () {
    test('fresh and unknown preferences fall back to Madinah', () {
      expect(AudioPreferenceMigration.migrateSelection(null),
          AudioCatalog.defaultAdhanId);
      expect(AudioPreferenceMigration.migrateSelection(''),
          AudioCatalog.defaultAdhanId);
      expect(AudioPreferenceMigration.migrateSelection(42),
          AudioCatalog.defaultAdhanId);
      expect(AudioPreferenceMigration.migrateSelection('removed.wav'),
          AudioCatalog.defaultAdhanId);
    });

    test('every legacy adhan filename falls back deterministically', () {
      for (final legacy in AudioPreferenceMigration.legacyAdhanFiles.keys) {
        expect(AudioPreferenceMigration.migrateSelection(legacy),
            AudioCatalog.defaultAdhanId);
      }
    });

    test('migration is idempotent for current values and special choices', () {
      for (final id in AudioCatalog.identifiers) {
        expect(AudioPreferenceMigration.migrateSelection(id), id);
        expect(
            AudioPreferenceMigration.migrateSelection(
                AudioPreferenceMigration.migrateSelection(id)),
            id);
      }
      for (final choice in ['silent', 'none', 'disabled']) {
        expect(AudioPreferenceMigration.migrateSelection(choice), choice);
      }
      expect(AudioPreferenceMigration.migrateSelection('notification.mp3'),
          AudioCatalog.shortNotificationId);
    });

    test('global snapshot preserves notification and unrelated preferences',
        () {
      expect(
        AudioPreferenceMigration.migratePreferenceSnapshot(
            {'theme_mode': 'dark'}),
        {
          'prayer_voice_key': AudioCatalog.defaultAdhanId,
          'theme_mode': 'dark',
        },
      );
      final before = <String, Object?>{
        'prayer_voice_key': 'yasir.mp3',
        'pre_fajr_reminder_enabled': true,
        'notifications_enabled': false,
        'theme_mode': 'dark',
      };
      final migrated =
          AudioPreferenceMigration.migratePreferenceSnapshot(before);
      expect(migrated, {
        'prayer_voice_key': AudioCatalog.defaultAdhanId,
        'pre_fajr_reminder_enabled': true,
        'notifications_enabled': false,
        'theme_mode': 'dark',
      });
      expect(before['prayer_voice_key'], 'yasir.mp3');
      expect(AudioPreferenceMigration.migratePreferenceSnapshot(migrated),
          migrated);
    });

    test('independent per-prayer choices are migrated without mutation', () {
      final before = <String, Object?>{
        'fajr': 'yasir.mp3',
        'dhuhr': AudioCatalog.khawajId,
        'isha': 'silent',
      };
      final migrated = AudioPreferenceMigration.migratePrayerSelections(before);
      expect(migrated, {
        'fajr': AudioCatalog.defaultAdhanId,
        'dhuhr': AudioCatalog.khawajId,
        'isha': 'silent',
      });
      expect(before['fajr'], 'yasir.mp3');
      expect(() => migrated['fajr'] = 'changed', throwsUnsupportedError);
    });

    test('journal resumes idempotently without replacing a newer valid choice',
        () {
      final journal = AudioPreferenceMigration.createJournal('yasir.mp3');
      final decoded = AudioPreferenceMigrationJournal.decode(journal.encode());
      expect(decoded, isNotNull);
      expect(
        AudioPreferenceMigration.recoveryTarget(
          currentValue: 'yasir.mp3',
          journal: decoded!,
        ),
        AudioCatalog.defaultAdhanId,
      );
      expect(
        AudioPreferenceMigration.recoveryTarget(
          currentValue: AudioCatalog.khawajId,
          journal: decoded,
        ),
        AudioCatalog.khawajId,
      );
      expect(
        AudioPreferenceMigration.recoveryTarget(
          currentValue: AudioCatalog.defaultAdhanId,
          journal: decoded,
        ),
        AudioCatalog.defaultAdhanId,
      );
      expect(
        AudioPreferenceMigrationJournal.decode('corrupt'),
        isNull,
      );
    });
  });
}
