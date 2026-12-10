import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/audio/audio_preference_migration.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'settings_persistence_reliability_test.dart'
    show FaultSettingsStore, ImmediatePrayerSyncLock, storedManualLocation;

const _ownedA = 0x40000001;
const _ownedB = 0x40000002;
const _unrelated = 7;
const _voice = 'flutter.$kPrayerVoiceKey';
const _version = 'flutter.${AudioPreferenceMigration.versionPreferenceKey}';
const _journal = 'flutter.${AudioPreferenceMigration.journalPreferenceKey}';

/// In-memory Android notification plugin: channels, pending requests, events.
class FakeAndroidNotifications extends AndroidFlutterLocalNotificationsPlugin {
  final channels = <String, AndroidNotificationChannel>{};
  final pending = <int>{};
  final events = <String>[];
  final created = <String>[];
  final scheduledDetails = <AndroidNotificationDetails?>[];
  bool unreadableChannels = false;
  String? failCreateOnce;
  Object? failSchedule;

  @override
  Future<bool> initialize({
    required AndroidInitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async =>
      true;

  @override
  Future<List<AndroidNotificationChannel>?> getNotificationChannels() async {
    events.add('read_channels');
    return unreadableChannels ? null : channels.values.toList();
  }

  @override
  Future<void> createNotificationChannel(
    AndroidNotificationChannel notificationChannel,
  ) async {
    if (notificationChannel.id == failCreateOnce) {
      failCreateOnce = null;
      throw PlatformException(code: 'channel_create_failed');
    }
    events.add('create:${notificationChannel.id}');
    created.add(notificationChannel.id);
    channels[notificationChannel.id] = notificationChannel;
  }

  @override
  Future<List<PendingNotificationRequest>>
      pendingNotificationRequests() async => [
            for (final id in pending) PendingNotificationRequest(id, '', '', '')
          ];

  @override
  Future<void> cancel({required int id, String? tag}) async {
    events.add('cancel:$id');
    pending.remove(id);
  }

  @override
  Future<bool?> canScheduleExactNotifications() async => true;

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required tz.TZDateTime scheduledDate,
    AndroidNotificationDetails? notificationDetails,
    required AndroidScheduleMode scheduleMode,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    if (failSchedule != null) throw failSchedule!;
    events.add('schedule:$id');
    scheduledDetails.add(notificationDetails);
    pending.add(id);
  }

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    AndroidNotificationDetails? notificationDetails,
    String? payload,
  }) async {
    events.add('show:${notificationDetails?.channelId}');
  }
}

AndroidNotificationChannel _legacy(
  String raw, {
  Importance importance = Importance.max,
  bool playSound = true,
}) =>
    AndroidNotificationChannel(
      'prayer_channel_$raw',
      raw,
      importance: importance,
      playSound: playSound,
      sound: playSound ? RawResourceAndroidNotificationSound(raw) : null,
    );

String _adhanChannel(String id) => AudioCatalog.byId(id)!.androidChannelId;
final _madinahChannel = _adhanChannel(AudioCatalog.madinahId);
final _shortChannel = AudioCatalog.shortNotification.androidChannelId;

void main() {
  late FakeSettingsHarness h;

  setUpAll(tzdata.initializeTimeZones);
  setUp(() => h = FakeSettingsHarness());

  group('Correction A: settings preflight is non-destructive', () {
    test('failed save after preflight keeps existing schedule and channels',
        () async {
      h.legacyInstall();
      await h.service.prepareAudioCatalog();
      h.store.failKey = _voice;
      await expectLater(
        h.repository.saveAppSettings(
          voice: AudioCatalog.basrawiId,
          preFajrReminder: true,
          calculation: const PrayerCalculationPreferences(),
        ),
        throwsA(isA<SettingsPersistenceFailure>()),
      );

      expect(h.android.pending, {_ownedA, _ownedB, _unrelated});
      expect(h.android.events.where((e) => e.startsWith('cancel')), isEmpty);
      expect(h.android.created, isEmpty);
      expect(h.store.data[_voice], 'yasir.mp3');
      expect(h.store.data[_version], isNull);
      final journal =
          AudioPreferenceMigrationJournal.decode(h.store.data[_journal]);
      expect(journal?.sourceValue, 'yasir.mp3');
    });

    test('scheduling after a failed save migrates from the real legacy channel',
        () async {
      h.legacyInstall();
      await h.service.prepareAudioCatalog();
      h.store.failKey = _voice;
      await expectLater(
        h.repository.saveAppSettings(
          voice: AudioCatalog.basrawiId,
          preFajrReminder: true,
          calculation: const PrayerCalculationPreferences(),
        ),
        throwsA(isA<SettingsPersistenceFailure>()),
      );
      h.store.failKey = null;

      expect(await h.service.scheduleCachedNotifications(), isTrue);
      expect(h.store.data[_voice], AudioCatalog.madinahId);
      expect(h.store.data[_version], AudioPreferenceMigration.currentVersion);
      expect(h.android.channels[_madinahChannel]!.importance, Importance.low);
      expect(h.android.pending, contains(_unrelated));
      expect(h.android.events, isNot(contains('cancel:$_unrelated')));
    });

    test('latest valid selection saved after preflight is preserved', () async {
      h.legacyInstall();
      await h.service.prepareAudioCatalog();
      await h.repository.saveAppSettings(
        voice: AudioCatalog.basrawiId,
        preFajrReminder: true,
        calculation: const PrayerCalculationPreferences(),
      );
      expect(h.android.events.where((e) => e.startsWith('cancel')), isEmpty);

      await h.service.scheduleCachedNotifications();
      expect(h.store.data[_voice], AudioCatalog.basrawiId);
      expect(h.store.data[_version], AudioPreferenceMigration.currentVersion);
      // Restrictions come from the journaled legacy channel, not a guess.
      expect(
        h.android.channels[_adhanChannel(AudioCatalog.basrawiId)]!.importance,
        Importance.low,
      );
    });

    test('destructive cancel happens after preference and channels are ready',
        () async {
      h.legacyInstall();
      await h.service.scheduleCachedNotifications();
      final events = h.android.events;
      final firstCancel = events.indexWhere((e) => e.startsWith('cancel'));
      final lastCreate = events.lastIndexWhere((e) => e.startsWith('create'));
      expect(firstCancel, greaterThan(lastCreate));
      expect(events.where((e) => e == 'cancel:$_ownedA'), hasLength(1));
    });

    test('partial channel creation failure is retried without a marker',
        () async {
      h.legacyInstall();
      h.android.failCreateOnce = _adhanChannel(AudioCatalog.khawajId);
      await expectLater(
          h.service.scheduleCachedNotifications(), throwsA(anything));
      expect(h.store.data[_version], isNull);
      expect(h.android.pending, containsAll([_ownedA, _ownedB, _unrelated]));

      await h.service.scheduleCachedNotifications();
      expect(h.store.data[_version], AudioPreferenceMigration.currentVersion);
      for (final entry in AudioCatalog.all) {
        expect(
            h.android.channels[entry.androidChannelId]!.importance,
            entry.id == AudioCatalog.shortNotificationId
                ? Importance.high
                : Importance.low);
      }
    });

    test('completion marker is not recorded when reconciliation fails',
        () async {
      h.legacyInstall();
      h.android.failSchedule = StateError('schedule rejected');
      await expectLater(
          h.service.scheduleCachedNotifications(), throwsA(anything));
      expect(h.store.data[_version], isNull);
      expect(h.store.data[_journal], isNotNull);

      h.android.failSchedule = null;
      await h.service.scheduleCachedNotifications();
      expect(h.store.data[_version], AudioPreferenceMigration.currentVersion);
    });

    test(
        'non-string persisted audio value: settings read is rejected without '
        'writes (accepted D03 recovery UI) and scheduling repairs it',
        () async {
      h.legacyInstall();
      h.store.data[_voice] = 42;
      await expectLater(h.repository.loadAppSettings(), throwsA(anything));
      await h.service.prepareAudioCatalog();
      expect(h.store.writes, [_journal]);
      expect(h.android.pending, {_ownedA, _ownedB, _unrelated});

      await h.service.scheduleCachedNotifications();
      expect(h.store.data[_voice], AudioCatalog.defaultAdhanId);
      expect(h.store.data[_version], AudioPreferenceMigration.currentVersion);
      expect((await h.repository.loadAppSettings()).voice,
          AudioCatalog.defaultAdhanId);
      // An unrecognized source has no legacy channel: defaults, not a guess.
      expect(h.android.channels[_madinahChannel]!.importance, Importance.max);
    });

    test('differently cased or unknown legacy filenames do not block migration',
        () async {
      for (final value in ['Yasir.MP3', 'foo.mp3']) {
        h = FakeSettingsHarness()..legacyInstall(voice: value);
        await h.service.scheduleCachedNotifications();
        expect(h.store.data[_version], AudioPreferenceMigration.currentVersion,
            reason: value);
        expect(h.store.data[_voice], AudioCatalog.madinahId, reason: value);
      }
      // A recognized legacy file (case-insensitive) still inherits its channel.
      h = FakeSettingsHarness()..legacyInstall(voice: 'Yasir.MP3');
      await h.service.scheduleCachedNotifications();
      expect(h.android.channels[_madinahChannel]!.importance, Importance.low);
    });
  });

  group('Correction B: Android channels are never created from a guess', () {
    test('immediate notification inherits the persisted legacy selection',
        () async {
      h.legacyInstall();
      await h.service.showImmediateNotification(
        title: 't',
        body: 'b',
        id: 1,
        soundId: AudioCatalog.madinahId,
      );
      expect(h.android.channels[_madinahChannel]!.importance, Importance.low);
      expect(h.android.events.last, 'show:$_madinahChannel');
      expect(h.android.pending, {_ownedA, _ownedB, _unrelated});
    });

    test('immediate notification inherits the journaled legacy source',
        () async {
      h.legacyInstall();
      await h.service.prepareAudioCatalog();
      await h.repository.saveAppSettings(
        voice: AudioCatalog.basrawiId,
        preFajrReminder: true,
        calculation: const PrayerCalculationPreferences(),
      );
      await h.service.showImmediateNotification(title: 't', body: 'b', id: 1);
      expect(h.android.channels[_madinahChannel]!.importance, Importance.low);
    });

    test('journaled missing legacy voice inherits the legacy default channel',
        () async {
      h.legacyInstall();
      h.store.data.remove(_voice);
      h.android.channels['prayer_channel_mishary'] =
          _legacy('mishary', importance: Importance.defaultImportance);
      await h.service.prepareAudioCatalog();
      await h.repository.saveAppSettings(
        voice: AudioCatalog.basrawiId,
        preFajrReminder: true,
        calculation: const PrayerCalculationPreferences(),
      );
      await h.service.showImmediateNotification(title: 't', body: 'b', id: 1);
      expect(h.android.channels[_madinahChannel]!.importance,
          Importance.defaultImportance);
    });

    test('custom URI sounds are kept in replacement channels', () {
      const custom = UriAndroidNotificationSound('content://media/ringtone/9');
      final channel = h.service.migrateAndroidNotificationChannel(
        AudioCatalog.byId(AudioCatalog.khawajId)!,
        const AndroidNotificationChannel('prayer_channel_mishary', 'old',
            sound: custom),
      );
      expect(
          (channel.sound as UriAndroidNotificationSound).sound, custom.sound);
    });

    test('missing default legacy channel does not block or guess', () async {
      h.legacyInstall(installMishary: false);
      await h.service.showImmediateNotification(title: 't', body: 'b', id: 1);
      expect(h.android.channels[_madinahChannel]!.importance, Importance.low);
    });

    test('user-configured replacement channels are left intact', () async {
      h.legacyInstall();
      h.android.channels[_madinahChannel] = AndroidNotificationChannel(
        _madinahChannel,
        'user',
        importance: Importance.min,
        playSound: false,
      );
      await h.service.showImmediateNotification(title: 't', body: 'b', id: 1);
      await h.service.scheduleCachedNotifications();
      expect(h.android.created, isNot(contains(_madinahChannel)));
      expect(h.android.channels[_madinahChannel]!.importance, Importance.min);
      expect(h.android.channels[_madinahChannel]!.playSound, isFalse);
    });

    test('muted legacy channel stays muted in replacements', () async {
      h.legacyInstall(mutedYasir: true);
      await h.service.scheduleCachedNotifications();
      for (final entry in AudioCatalog.entries) {
        final channel = h.android.channels[entry.androidChannelId]!;
        expect(channel.playSound, isFalse, reason: entry.id);
        expect(channel.sound, isNull, reason: entry.id);
      }
    });

    test('removed raw resources are not carried into replacement channels', () {
      final channel = h.service.migrateAndroidNotificationChannel(
        AudioCatalog.byId(AudioCatalog.khawajId)!,
        const AndroidNotificationChannel(
          'prayer_channel_mishary',
          'old',
          sound: RawResourceAndroidNotificationSound('retired_azan'),
        ),
      );
      final sound = channel.sound as RawResourceAndroidNotificationSound;
      expect(sound.sound,
          AudioCatalog.byId(AudioCatalog.khawajId)!.androidRawResourceName);
    });

    test('unreadable channel state aborts before any cancellation', () async {
      h.legacyInstall();
      h.android.unreadableChannels = true;
      await expectLater(
          h.service.scheduleCachedNotifications(), throwsA(isA<StateError>()));
      await expectLater(
        h.service.showImmediateNotification(title: 't', body: 'b', id: 1),
        throwsA(isA<StateError>()),
      );
      expect(h.android.pending, {_ownedA, _ownedB, _unrelated});
      expect(h.android.created, isEmpty);
      expect(h.store.data[_voice], 'yasir.mp3');
    });

    test('fresh installation creates default channels and completes', () async {
      h.store.data['flutter.applied_location_snapshot_v1'] =
          storedManualLocation;
      await h.service.scheduleCachedNotifications();
      expect(h.store.data[_version], AudioPreferenceMigration.currentVersion);
      expect(h.store.data[_voice], AudioCatalog.madinahId);
      final madinah = h.android.channels[_madinahChannel]!;
      expect(madinah.importance, Importance.max);
      expect(madinah.playSound, isTrue);
      expect(h.android.channels[_shortChannel], isNotNull);
      expect(h.android.channels['prayer_reminder_channel'], isNotNull);
    });
  });

  group('RC-01-R5: Android 16 forced grouping', () {
    test('every scheduled alert joins the app group and alerts itself',
        () async {
      h.legacyInstall();
      expect(await h.service.scheduleCachedNotifications(), isTrue);

      final details = h.android.scheduledDetails;
      expect(details, isNotEmpty);
      for (final d in details) {
        expect(d!.groupKey, 'salat_time_prayer_alerts');
        expect(d.setAsGroupSummary, isFalse);
        expect(d.groupAlertBehavior, GroupAlertBehavior.all);
      }
    });
  });
}

class FakeSettingsHarness {
  FakeSettingsHarness() {
    store.install();
    FlutterLocalNotificationsPlatform.instance = android;
  }

  final store = FaultSettingsStore();
  final android = FakeAndroidNotifications();
  late final service =
      NotificationService(syncLock: ImmediatePrayerSyncLock(), isAndroid: true);
  late final repository =
      PrayerCalculationSettingsRepository(syncLock: ImmediatePrayerSyncLock());

  /// A pre-AUDIO-05 install: legacy voice, legacy channels, live schedule.
  void legacyInstall({
    String voice = 'yasir.mp3',
    bool installMishary = true,
    bool mutedYasir = false,
  }) {
    store.data[_voice] = voice;
    store.data['flutter.applied_location_snapshot_v1'] = storedManualLocation;
    for (final channel in [
      _legacy('yasir', importance: Importance.low, playSound: !mutedYasir),
      if (installMishary) _legacy('mishary'),
      _legacy('notification', importance: Importance.high),
    ]) {
      android.channels[channel.id] = channel;
    }
    android.pending.addAll([_ownedA, _ownedB, _unrelated]);
  }
}
