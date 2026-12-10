import 'dart:developer' as developer;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show debugPrintSynchronously, kDebugMode, visibleForTesting;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../audio/audio_catalog.dart';
import '../audio/audio_preference_migration.dart';
import '../repositories/location_repository.dart';
import '../repositories/prayer_calculation_settings_repository.dart';
import 'prayer_calculation.dart';
import 'prayer_location_zone.dart';
import 'prayer_notification_reconciler.dart';
import 'prayer_notification_scheduler.dart';
import 'prayer_schedule.dart';
import 'prayer_sync_lock.dart';

final notificationServiceProvider = Provider((ref) => NotificationService());

const String kPrayerVoiceKey = 'prayer_voice_key';
const String kPreFajrReminderEnabled = 'pre_fajr_reminder_enabled';
const bool prayerDebugNotificationTestEnabled =
    bool.fromEnvironment('PRAYER_DEBUG_NOTIFICATION_TEST');

@visibleForTesting
bool iosNotificationPermissionIsEnabled(NotificationsEnabledOptions? status) =>
    status?.isEnabled == true || status?.isProvisionalEnabled == true;

/// permission_handler_apple reports iOS "not determined" as denied and a real
/// denial as permanently denied. Returns true only when iOS has never been
/// asked, which is the only state where the system prompt can appear.
@visibleForTesting
bool? iosNotificationRequestNeeded(PermissionStatus status) => switch (status) {
      PermissionStatus.denied => true,
      PermissionStatus.permanentlyDenied ||
      PermissionStatus.restricted ||
      PermissionStatus.granted ||
      PermissionStatus.limited ||
      PermissionStatus.provisional =>
        false,
    };

@visibleForTesting
Future<bool> dispatchNotificationPermissionRequest({
  required bool isAndroid,
  required bool isIOS,
  required bool isMacOS,
  required Future<bool?> Function() requestAndroid,
  required Future<bool?> Function() requestIOS,
  required Future<bool?> Function() requestMacOS,
}) async {
  if (isAndroid) return await requestAndroid() ?? true;
  if (isIOS) return await requestIOS() ?? false;
  if (isMacOS) return await requestMacOS() ?? false;
  return true;
}

@visibleForTesting
Future<void> submitWithExactAlarmFallback({
  required bool exactAllowed,
  required Future<void> Function(AndroidScheduleMode mode) submit,
}) async {
  if (!exactAllowed) {
    await submit(AndroidScheduleMode.inexactAllowWhileIdle);
    return;
  }
  try {
    await submit(AndroidScheduleMode.exactAllowWhileIdle);
  } on PlatformException catch (error) {
    if (error.code != 'exact_alarms_not_permitted') rethrow;
    await submit(AndroidScheduleMode.inexactAllowWhileIdle);
  }
}

@visibleForTesting
String? iosNotificationSoundFileName(String? soundId) =>
    soundId == null || AudioPreferenceMigration.isSilentChoice(soundId)
        ? null
        : AudioCatalog.byId(soundId)?.iosNotificationResource;

class NotificationService
    implements PrayerNotificationGateway, PrayerNotificationScheduler {
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void>? _initialization;
  late final PrayerNotificationReconciler _reconciler;
  final PrayerSyncLock _syncLock;
  final void Function(String phase, int elapsedMs)? _onDiagnosticTiming;
  // Host tests cannot override dart:io Platform; production uses its value.
  final bool _isAndroid;
  bool? _exactAtLastSchedule;

  NotificationService({
    PrayerSyncLock? syncLock,
    void Function(String phase, int elapsedMs)? onDiagnosticTiming,
    @visibleForTesting bool? isAndroid,
  })  : _syncLock = syncLock ?? PrayerSyncLock(),
        _onDiagnosticTiming = onDiagnosticTiming,
        _isAndroid = isAndroid ?? Platform.isAndroid {
    _reconciler = PrayerNotificationReconciler(
      this,
      capacity: Platform.isIOS ? 60 : 480,
      recoverCachedOnFirstReconcile: _isAndroid,
    );
  }

  Future<void> _initializeNotifications() async {
    const androidInit =
        AndroidInitializationSettings('@drawable/ic_launcher_monochrome');

    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const settings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    await flutterLocalNotificationsPlugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        developer.log('📩 Notification tapped: ${response.payload}');
      },
    );

    developer.log('✅ NotificationService initialized');
  }

  static const List<String> _legacyAndroidSoundNames = [
    'yasir',
    'naseer',
    'mishary',
    'abdulbasit',
    'mekkah',
    'notification',
  ];

  static final Set<String> _currentAndroidSoundNames = {
    for (final entry in AudioCatalog.all) entry.androidRawResourceName,
  };

  Future<List<AndroidNotificationChannel>> _planAndroidChannels({
    required Object? legacyVoice,
  }) async {
    if (!_isAndroid) return const [];
    final android =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (android == null) {
      throw StateError('Android notification channel API is unavailable');
    }

    final installed = await android.getNotificationChannels();
    if (installed == null) {
      throw StateError('Cannot read Android notification channel settings');
    }
    final channelsById = {for (final channel in installed) channel.id: channel};
    final missing = AudioCatalog.all
        .where((entry) => !channelsById.containsKey(entry.androidChannelId))
        .toList();

    // A legacy channel that was never created has no user restrictions to
    // inherit; only unreadable channel state (above) aborts.
    final legacyAdhanId = _legacyChannelId(legacyVoice);
    final inheritedAdhan =
        legacyAdhanId == null ? null : channelsById[legacyAdhanId];
    final inheritedNotification = channelsById['prayer_channel_notification'];

    final planned = <AndroidNotificationChannel>[];
    for (final entry in missing) {
      final inherited = entry.id == AudioCatalog.shortNotificationId
          ? inheritedNotification
          : inheritedAdhan;
      planned.add(migrateAndroidNotificationChannel(entry, inherited));
    }

    if (!channelsById.containsKey('prayer_reminder_channel')) {
      planned.add(
        const AndroidNotificationChannel(
          'prayer_reminder_channel',
          'تذكيرات الصلاة',
          description: 'تنبيهات بدون صوت مخصص',
          importance: Importance.high,
          playSound: false,
        ),
      );
    }
    return planned;
  }

  Future<void> _applyAndroidChannelPlan(
    List<AndroidNotificationChannel> channels,
  ) async {
    if (!_isAndroid || channels.isEmpty) return;
    final android =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) {
      throw StateError('Android notification channel API is unavailable');
    }
    for (final channel in channels) {
      await android.createNotificationChannel(channel);
    }
  }

  Future<void> _ensureAndroidChannels({required Object? legacyVoice}) async {
    final channels = await _planAndroidChannels(legacyVoice: legacyVoice);
    await _applyAndroidChannelPlan(channels);
  }

  /// The pre-AUDIO-05 channel for a stored legacy voice. A missing value was
  /// the legacy `mishary.mp3` default; anything unrecognized has no channel.
  String? _legacyChannelId(Object? legacyVoice) {
    if (legacyVoice == null) return 'prayer_channel_mishary';
    if (legacyVoice is! String) return null;
    final raw = legacyVoice.trim().toLowerCase().split('.').first;
    return _legacyAndroidSoundNames.contains(raw)
        ? 'prayer_channel_$raw'
        : null;
  }

  /// Legacy source for channel restrictions: the journaled pre-migration value
  /// when present, otherwise the stored selection.
  Future<void> _ensureAndroidChannelsForPersistedSelection() =>
      _syncLock.withLock(() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        final journal = AudioPreferenceMigrationJournal.decode(
          prefs.get(AudioPreferenceMigration.journalPreferenceKey),
        );
        // A journaled null source is the legacy default, not "no journal".
        await _ensureAndroidChannels(
          legacyVoice: journal != null
              ? journal.sourceValue
              : prefs.get(kPrayerVoiceKey),
        );
      });

  @visibleForTesting
  AndroidNotificationChannel migrateAndroidNotificationChannel(
    AudioCatalogEntry entry,
    AndroidNotificationChannel? previous,
  ) {
    final rawName = entry.androidRawResourceName;
    final previousSound = previous?.sound;
    final sound = switch (previousSound) {
      RawResourceAndroidNotificationSound(:final sound)
          when !_currentAndroidSoundNames.contains(sound) =>
        RawResourceAndroidNotificationSound(rawName),
      final customSound when customSound != null => customSound,
      _ => RawResourceAndroidNotificationSound(rawName),
    };
    final playSound = previous?.playSound ?? true;
    return AndroidNotificationChannel(
      entry.androidChannelId,
      entry.arabicName,
      description: 'تنبيهات الصلاة',
      groupId: previous?.groupId,
      importance: previous?.importance ?? Importance.max,
      bypassDnd: previous?.bypassDnd ?? false,
      playSound: playSound,
      sound: playSound ? sound : null,
      enableVibration: previous?.enableVibration ?? true,
      vibrationPattern: previous?.vibrationPattern,
      showBadge: previous?.showBadge ?? true,
      enableLights: previous?.enableLights ?? false,
      ledColor: previous?.ledColor,
      audioAttributesUsage:
          previous?.audioAttributesUsage ?? AudioAttributesUsage.notification,
    );
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!_isAndroid) return true;

    await _ensureInitialized();

    final android =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;

    try {
      return await android.canScheduleExactNotifications() ?? false;
    } catch (e) {
      developer.log('⚠️ Exact alarm check error: $e');
      return false;
    }
  }

  Future<bool> requestExactAlarmsPermission() async {
    if (!_isAndroid) return true;
    await _ensureInitialized();
    final android =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    try {
      return await android.requestExactAlarmsPermission() ?? false;
    } catch (e) {
      developer.log('⚠️ Exact alarm permission request error: $e');
      return false;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    try {
      await _ensureInitialized();
      if (_isAndroid) {
        final android = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (android != null) {
          return await android.areNotificationsEnabled() ?? true;
        }
      }

      if (Platform.isIOS) {
        final ios = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        if (ios == null) return false;
        return iosNotificationPermissionIsEnabled(
          await ios.checkPermissions(),
        );
      }

      return true;
    } catch (e) {
      developer.log('⚠️ areNotificationsEnabled error: $e');
      return Platform.isIOS ? false : true;
    }
  }

  /// True when iOS has never been asked for notification permission, false
  /// when it has been answered, null off iOS or when the status is unreadable.
  Future<bool?> notificationRequestNeeded() async {
    if (!Platform.isIOS) return null;
    try {
      return iosNotificationRequestNeeded(await Permission.notification.status);
    } catch (e) {
      developer.log('⚠️ notification authorization status error: $e');
      return null;
    }
  }

  @override
  Future<bool> requestPermissions() async {
    try {
      await _ensureInitialized();
      final android =
          flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final ios =
          flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      final mac =
          flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin>();
      return await dispatchNotificationPermissionRequest(
        isAndroid: _isAndroid,
        isIOS: Platform.isIOS,
        isMacOS: Platform.isMacOS,
        requestAndroid: () async => android?.requestNotificationsPermission(),
        requestIOS: () async => ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        ),
        requestMacOS: () async => mac?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        ),
      );
    } catch (e) {
      developer.log('⚠️ requestPermissions error: $e');
      return false;
    }
  }

  Future<bool> openNotificationSettings() async {
    try {
      return await openAppSettings();
    } catch (error) {
      developer.log('Could not open notification settings: $error');
      return false;
    }
  }

  Future<void> showImmediateNotification({
    required String title,
    required String body,
    required int id,
    String? soundId,
  }) async {
    await _ensureInitialized();

    AndroidNotificationDetails? androidDetails;
    DarwinNotificationDetails? iosDetails;

    if (_isAndroid) {
      final entry = soundId == null ? null : AudioCatalog.byId(soundId);
      final silent =
          soundId != null && AudioPreferenceMigration.isSilentChoice(soundId);
      if (soundId != null && entry == null && !silent) {
        throw ArgumentError.value(soundId, 'soundId', 'Unknown audio ID');
      }
      await _ensureAndroidChannelsForPersistedSelection();
      final channelId = entry?.androidChannelId ?? 'prayer_reminder_channel';

      androidDetails = AndroidNotificationDetails(
        channelId,
        'مواقيت الصلاة',
        importance: Importance.max,
        priority: Priority.high,
        playSound: entry != null && !silent,
        sound: entry == null
            ? null
            : RawResourceAndroidNotificationSound(entry.androidRawResourceName),
      );

      iosDetails = const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
      );
    } else if (Platform.isIOS) {
      final sound = iosNotificationSoundFileName(soundId);

      iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentSound: sound != null,
        sound: sound,
      );
    } else {
      iosDetails = const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
      );
    }

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await flutterLocalNotificationsPlugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }

  Future<void> _ensureInitialized() async {
    final pending = _initialization ??= _initializeNotifications();
    try {
      await pending;
    } catch (_) {
      if (identical(_initialization, pending)) _initialization = null;
      rethrow;
    }
  }

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) =>
      _syncLock.withLock(() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        // A newer location can be saved while an older foreground refresh is
        // waiting for the lock. The latest atomic snapshot wins.
        final cached = await LocationRepository().loadCachedLocation();
        final current = cached == null
            ? coordinates
            : PrayerCoordinates(
                cached.latitude,
                cached.longitude,
                countryCode: cached.countryCode,
              );
        final zoneId = cached?.zoneId ??
            PrayerLocationZone.forCoordinates(
              coordinates.latitude,
              coordinates.longitude,
            );
        await _scheduleLocked(current, zoneId, prefs);
      });

  /// Settings-save preflight. Records the migration journal so the legacy
  /// source survives the save; it never cancels, rewrites or creates channels.
  /// The destructive migration runs later inside [_scheduleLocked].
  Future<void> prepareAudioCatalog() => _syncLock.withLock(() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        await _recordAudioMigrationJournal(prefs);
      });

  /// Refreshes from persisted state only; safe for a headless WorkManager run.
  /// A missing location leaves the existing OS schedule untouched.
  Future<bool> scheduleCachedNotifications() => _syncLock.withLock(() async {
        final cacheReadClock = Stopwatch()..start();
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        final cached = await LocationRepository().loadCachedLocation();
        _recordNotificationTiming(
            'preferences_and_cached_location_read', cacheReadClock);
        if (cached == null) return false;
        final reconcileClock = Stopwatch()..start();
        await _scheduleLocked(
          PrayerCoordinates(
            cached.latitude,
            cached.longitude,
            countryCode: cached.countryCode,
          ),
          cached.zoneId,
          prefs,
        );
        _recordNotificationTiming(
            'cached_notification_reconcile', reconcileClock);
        return true;
      });

  Future<void> _scheduleLocked(
    PrayerCoordinates coordinates,
    String zoneId,
    SharedPreferences prefs,
  ) async {
    final reconcileClock = Stopwatch()..start();
    await _ensureInitialized();
    // A pending request keeps the alarm mode it was submitted with.
    if (_isAndroid) {
      final exact = await canScheduleExactAlarms();
      if (_exactAtLastSchedule != null && exact != _exactAtLastSchedule) {
        _reconciler.resubmitOnNextReconcile();
      }
      _exactAtLastSchedule = exact;
    }
    final migration = await _prepareAudioMigration(prefs);
    await _reconciler.reconcileWith(() async {
      final pluginInitClock = Stopwatch()..start();
      await _ensureInitialized();
      _recordNotificationTiming('notification_plugin_init', pluginInitClock);
      final calculationPreferencesClock = Stopwatch()..start();
      final voice =
          prefs.getString(kPrayerVoiceKey) ?? AudioCatalog.defaultAdhanId;
      final reminderEnabled = prefs.getBool(kPreFajrReminderEnabled) ?? true;
      final calculationSettings =
          PrayerCalculationSettingsRepository().loadFrom(prefs);
      _recordNotificationTiming(
        'calculation_preferences_read',
        calculationPreferencesClock,
      );
      final calculationClock = Stopwatch()..start();
      final schedule = PrayerSchedule.upcoming(
        coordinates: coordinates,
        now: DateTime.now(),
        voice: voice,
        preFajrReminder: reminderEnabled,
        preferences: calculationSettings,
        zoneId: PrayerLocationZone.fromVerifiedId(zoneId).name,
        maxPending: Platform.isIOS
            ? PrayerSchedule.maxPendingIos
            : PrayerSchedule.maxPendingAndroid,
      );
      _recordNotificationTiming(
          'prayer_schedule_calculation', calculationClock);
      return schedule;
    });
    if (migration != null) {
      await prefs.setInt(
        AudioPreferenceMigration.versionPreferenceKey,
        AudioPreferenceMigration.currentVersion,
      );
      await prefs.reload();
      if (prefs.getInt(AudioPreferenceMigration.versionPreferenceKey) !=
          AudioPreferenceMigration.currentVersion) {
        throw StateError('Audio migration completion was not verified');
      }
    }
    _recordNotificationTiming('notification_reconciler_total', reconcileClock);
  }

  Future<AudioPreferenceMigrationJournal?> _prepareAudioMigration(
    SharedPreferences prefs,
  ) async {
    final version = prefs.getInt(AudioPreferenceMigration.versionPreferenceKey);
    final current = prefs.get(kPrayerVoiceKey);
    final storedJournal = AudioPreferenceMigrationJournal.decode(
      prefs.get(AudioPreferenceMigration.journalPreferenceKey),
    );
    final needsMigration = version != AudioPreferenceMigration.currentVersion ||
        !AudioPreferenceMigration.isCurrentSelection(current);
    if (!needsMigration && storedJournal == null) {
      await _ensureAndroidChannels(legacyVoice: current);
      return null;
    }
    if (!needsMigration) {
      await _ensureAndroidChannels(
        legacyVoice: storedJournal?.sourceValue ?? current,
      );
      return null;
    }

    final journal = (await _recordAudioMigrationJournal(prefs))!;
    final target = AudioPreferenceMigration.recoveryTarget(
      currentValue: current,
      journal: journal,
    );

    // Read legacy restrictions, persist the canonical preference and apply the
    // immutable v2 channels before the only destructive step: cancelling
    // app-owned requests so the reconciler resubmits them with the new sound.
    final channelPlan =
        await _planAndroidChannels(legacyVoice: journal.sourceValue);
    if (current != target) {
      if (!await prefs.setString(kPrayerVoiceKey, target)) {
        throw StateError('Audio preference migration write failed');
      }
    }
    await prefs.reload();
    if (prefs.getString(kPrayerVoiceKey) != target) {
      throw StateError('Audio preference migration was not verified');
    }
    await _applyAndroidChannelPlan(channelPlan);
    if (_isAndroid || Platform.isIOS) {
      final pending = await pendingIds();
      for (final id in pending) {
        if (PrayerNotification.ownsId(id)) await cancel(id);
      }
    }
    return journal;
  }

  /// Returns the verified journal for a pending migration, recording it first
  /// if needed; null when no migration is pending.
  Future<AudioPreferenceMigrationJournal?> _recordAudioMigrationJournal(
    SharedPreferences prefs,
  ) async {
    final current = prefs.get(kPrayerVoiceKey);
    final needsMigration =
        prefs.getInt(AudioPreferenceMigration.versionPreferenceKey) !=
                AudioPreferenceMigration.currentVersion ||
            !AudioPreferenceMigration.isCurrentSelection(current);
    if (!needsMigration) return null;
    final stored = AudioPreferenceMigrationJournal.decode(
      prefs.get(AudioPreferenceMigration.journalPreferenceKey),
    );
    if (stored != null) return stored;
    final journal = AudioPreferenceMigration.createJournal(current);
    final encoded = journal.encode();
    if (!await prefs.setString(
      AudioPreferenceMigration.journalPreferenceKey,
      encoded,
    )) {
      throw StateError('Audio migration journal could not be recorded');
    }
    await prefs.reload();
    if (prefs.getString(AudioPreferenceMigration.journalPreferenceKey) !=
        encoded) {
      throw StateError('Audio migration journal could not be verified');
    }
    return journal;
  }

  @override
  Future<Set<int>> pendingIds() async {
    await _ensureInitialized();
    final pending =
        await flutterLocalNotificationsPlugin.pendingNotificationRequests();
    return pending.map((request) => request.id).toSet();
  }

  @override
  Future<void> schedule(PrayerNotification notification) async {
    await _ensureInitialized();
    final when = tz.TZDateTime.from(
      notification.when,
      PrayerLocationZone.fromVerifiedId(notification.zoneId),
    );
    final entry = AudioCatalog.byId(notification.soundId);
    final silent =
        AudioPreferenceMigration.isSilentChoice(notification.soundId);
    if (entry == null && !silent) {
      throw ArgumentError.value(
        notification.soundId,
        'notification.soundId',
        'Unknown audio catalog ID',
      );
    }
    final androidDetails = AndroidNotificationDetails(
      entry?.androidChannelId ?? 'prayer_reminder_channel',
      notification.isReminder ? 'تذكير' : 'أذان',
      importance: Importance.max,
      priority: Priority.high,
      // Android 16 force-groups and silences ungrouped notifications before
      // alerting; an app group is only regrouped after its sound starts.
      groupKey: 'salat_time_prayer_alerts',
      playSound: !silent,
      sound: entry == null
          ? null
          : RawResourceAndroidNotificationSound(entry.androidRawResourceName),
    );
    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: !silent,
      sound: iosNotificationSoundFileName(notification.soundId),
    );
    final details = NotificationDetails(
      android: _isAndroid ? androidDetails : null,
      iOS: Platform.isIOS ? iosDetails : null,
    );

    Future<void> submit(AndroidScheduleMode mode) =>
        flutterLocalNotificationsPlugin.zonedSchedule(
          id: notification.id,
          title: notification.title,
          body: notification.body,
          scheduledDate: when,
          notificationDetails: details,
          androidScheduleMode: mode,
        );

    final exact = _isAndroid && await canScheduleExactAlarms();
    await submitWithExactAlarmFallback(exactAllowed: exact, submit: submit);
  }

  /// Schedules one isolated test notification using the selected adhan channel.
  /// This is reachable only in a Debug build with an explicit Dart define.
  Future<void> scheduleDebugTestNotification({
    required String soundId,
  }) async {
    if (!kDebugMode || !prayerDebugNotificationTestEnabled) {
      throw StateError('Debug notification testing is not enabled');
    }
    await _ensureInitialized();
    await _ensureAndroidChannelsForPersistedSelection();
    final zone = tz.local;
    await schedule(PrayerNotification(
      id: 0x3fffffff,
      when: DateTime.now().toUtc().add(const Duration(seconds: 15)),
      zoneId: zone.name,
      title: 'اختبار إشعار الأذان',
      body: 'تنبيه اختباري فقط، وليس موعد صلاة حقيقيًا.',
      soundId: soundId,
      isReminder: false,
    ));
  }

  @override
  Future<void> cancel(int id) async {
    await _ensureInitialized();
    await flutterLocalNotificationsPlugin.cancel(id: id);
  }

  Future<void> cancelAllNotifications() => _syncLock.withLock(() async {
        for (final id in await pendingIds()) {
          if (PrayerNotification.ownsId(id) || (id >= 0 && id <= 5)) {
            await cancel(id);
          }
        }
      });

  void _recordNotificationTiming(String phase, Stopwatch stopwatch) {
    if (!kDebugMode) return;
    final elapsedMs = stopwatch.elapsedMilliseconds;
    debugPrintSynchronously(
      'PRAYER_PERF source=notifications phase=$phase duration_ms=$elapsedMs',
    );
    _onDiagnosticTiming?.call(phase, elapsedMs);
  }
}
