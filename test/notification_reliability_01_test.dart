import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'audio_05_r1_migration_test.dart'
    show FakeAndroidNotifications, FakeSettingsHarness;
import 'settings_persistence_reliability_test.dart' show ImmediatePrayerSyncLock, storedManualLocation;

/// Records the mode and channel of the latest submission for each ID.
class _ModeRecordingNotifications extends FakeAndroidNotifications {
  bool exactAllowed = false;
  final titles = <int, String?>{};
  final submitted = <int, (AndroidScheduleMode, String?)>{};
  int submissions = 0;
  void Function()? onSubmit;

  @override
  Future<bool?> canScheduleExactNotifications() async => exactAllowed;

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
    submissions++;
    titles[id] = title;
    submitted[id] = (scheduleMode, notificationDetails?.channelId);
    pending.add(id);
    onSubmit?.call();
  }
}

const _coordinates = PrayerCoordinates(41.01, 28.97, countryCode: 'TR');

void main() {
  late _ModeRecordingNotifications android;
  late FakeSettingsHarness h;

  setUpAll(tzdata.initializeTimeZones);
  setUp(() {
    h = FakeSettingsHarness();
    android = _ModeRecordingNotifications();
    FlutterLocalNotificationsPlatform.instance = android;
    h.store.data['flutter.applied_location_snapshot_v1'] = storedManualLocation;
  });

  Set<AndroidScheduleMode> pendingModes() =>
      {for (final id in android.pending) android.submitted[id]!.$1};
  Set<String?> pendingChannels() =>
      {for (final id in android.pending) android.submitted[id]!.$2};

  test('granting exact alarms upgrades every pending request without restart',
      () async {
    await h.service.scheduleAllNotifications(_coordinates);
    final ids = {...android.pending};
    final channels = pendingChannels();
    expect(pendingModes(), {AndroidScheduleMode.inexactAllowWhileIdle});
    expect(channels, contains(AudioCatalog.shortNotification.androidChannelId),
        reason: 'pre-Fajr reminders are part of the schedule');

    android.exactAllowed = true;
    await h.service.scheduleAllNotifications(_coordinates);

    expect(pendingModes(), {AndroidScheduleMode.exactAllowWhileIdle});
    expect(android.pending, ids, reason: 'same IDs, so no duplicates or losses');
    expect(pendingChannels(), channels);
  });

  test('an unchanged capability does not resubmit the schedule', () async {
    await h.service.scheduleAllNotifications(_coordinates);
    final first = android.submissions;
    await h.service.scheduleAllNotifications(_coordinates);
    expect(android.submissions, first);
  });

  test('losing and regaining the capability follows it both ways', () async {
    android.exactAllowed = true;
    await h.service.scheduleAllNotifications(_coordinates);
    android.exactAllowed = false;
    await h.service.scheduleAllNotifications(_coordinates);
    expect(pendingModes(), {AndroidScheduleMode.inexactAllowWhileIdle});
    android.exactAllowed = true;
    await h.service.scheduleAllNotifications(_coordinates);
    expect(pendingModes(), {AndroidScheduleMode.exactAllowWhileIdle});
  });

  test('recovery leaves disabled reminders disabled', () async {
    h.store.data['flutter.$kPreFajrReminderEnabled'] = false;
    h.store.data['flutter.$kSunriseReminderEnabled'] = false;
    await h.service.scheduleAllNotifications(_coordinates);
    android.exactAllowed = true;
    await h.service.scheduleAllNotifications(_coordinates);
    expect(pendingChannels(),
        isNot(contains(AudioCatalog.shortNotification.androidChannelId)));
  });

  // Characterization of the cached refresh as the boot job runs it. These pass
  // without a source change; the wiring test below is the one that needed it.
  group('boot recovery in a fresh engine', () {
    Future<Set<int>> revokeAndReboot() async {
      android.exactAllowed = true;
      await h.service.scheduleAllNotifications(_coordinates);
      final ids = {...android.pending};
      android.exactAllowed = false;
      return ids;
    }

    NotificationService freshEngine() => NotificationService(
        syncLock: ImmediatePrayerSyncLock(), isAndroid: true);

    test('restores the whole window inexactly after the plugin dropped it',
        () async {
      final ids = await revokeAndReboot();
      android.pending.clear();
      await freshEngine().scheduleCachedNotifications();
      expect(android.pending, ids);
      expect(pendingModes(), {AndroidScheduleMode.inexactAllowWhileIdle});
    });

    test('restores sunrise by default while pre-Fajr is disabled', () async {
      h.store.data['flutter.$kPreFajrReminderEnabled'] = false;
      final ids = await revokeAndReboot();
      android.pending.clear();
      await freshEngine().scheduleCachedNotifications();
      expect(android.pending, ids);
      final titles = android.pending.map((id) => android.titles[id]);
      expect(titles, isNot(contains('تذكير قبل الفجر')));
      expect(titles, contains('حان وقت الشروق'));
      for (final id in android.pending.where(
          (id) => android.titles[id] == 'حان وقت الشروق')) {
        expect(android.submitted[id]!.$2, AudioCatalog.shortNotification.androidChannelId);
      }
    });

    test('disabling sunrise keeps the pre-Fajr reminder through reboot', () async {
      h.store.data['flutter.$kSunriseReminderEnabled'] = false;
      final ids = await revokeAndReboot();
      android.pending.clear();
      await freshEngine().scheduleCachedNotifications();
      expect(android.pending, ids);
      final titles = android.pending.map((id) => android.titles[id]);
      expect(titles, contains('تذكير قبل الفجر'));
      expect(titles, isNot(contains('حان وقت الشروق')));
    });

    test('completes when the plugin drops stale requests mid-run', () async {
      final ids = await revokeAndReboot();
      android.submitted.clear();
      android.onSubmit = () {
        android.onSubmit = null;
        android.pending.removeWhere((id) => !android.submitted.containsKey(id));
      };
      await freshEngine().scheduleCachedNotifications();
      expect(android.pending, ids);
      expect(pendingModes(), {AndroidScheduleMode.inexactAllowWhileIdle});
    });
  });

  test('update, permission and boot broadcasts run the cached refresh task', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final receiver =
        manifest.split('.NotificationRecoveryReceiver').last.split('</receiver>');
    expect(receiver.first, contains('android:exported="false"'));
    expect(receiver.first,
        contains('android.intent.action.MY_PACKAGE_REPLACED'));
    expect(
        receiver.first,
        contains(
            'android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED'));
    expect(
        receiver.first, contains('android.intent.action.BOOT_COMPLETED'));

    final kotlin = File('android/app/src/main/kotlin/com/example/'
            'prayer_times_app/NotificationRecoveryReceiver.kt')
        .readAsStringSync();
    final dart = File('lib/data/services/prayer_background_work.dart')
        .readAsStringSync();
    const task = 'refresh_prayer_notification_window_recovery';
    expect(kotlin, contains('"$task"'));
    expect(kotlin, contains('Intent.ACTION_BOOT_COMPLETED'));
    // Cancelling a running job would strand the Android scheduling lock.
    expect(kotlin, contains('existingWorkPolicy = ExistingWorkPolicy.APPEND,'));
    expect(dart, contains("'$task'"));
    expect(dart, contains('prayerRefreshRecoveryTaskName => '));
  });
}
