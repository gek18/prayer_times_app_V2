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
String iosNotificationSoundFileName(String? soundFileName) {
  if (soundFileName == null) return 'notification.caf';
  final base = soundFileName.split('.').first;
  return '$base.caf';
}

class NotificationService
    implements PrayerNotificationGateway, PrayerNotificationScheduler {
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void>? _initialization;
  late final PrayerNotificationReconciler _reconciler;
  final PrayerSyncLock _syncLock;
  final void Function(String phase, int elapsedMs)? _onDiagnosticTiming;

  NotificationService({
    PrayerSyncLock? syncLock,
    void Function(String phase, int elapsedMs)? onDiagnosticTiming,
  })  : _syncLock = syncLock ?? PrayerSyncLock(),
        _onDiagnosticTiming = onDiagnosticTiming {
    _reconciler = PrayerNotificationReconciler(
      this,
      capacity: Platform.isIOS ? 60 : 480,
      recoverCachedOnFirstReconcile: Platform.isAndroid,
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

    if (Platform.isAndroid) {
      await _createAndroidChannels();
    }

    developer.log('✅ NotificationService initialized');
  }

  static const List<String> _muezzinRawSounds = [
    'yasir',
    'naseer',
    'mishary',
    'abdulbasit',
    'mekkah',
    'notification',
  ];

  Future<void> _createAndroidChannels() async {
    final android =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (android == null) return;

    for (final sound in _muezzinRawSounds) {
      final channel = AndroidNotificationChannel(
        'prayer_channel_$sound',
        'أذان/تنبيه (${sound.toUpperCase()})',
        description: 'تنبيهات الصلاة بصوت $sound',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(sound),
      );
      await android.createNotificationChannel(channel);
    }

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        'prayer_reminder_channel',
        'تذكيرات الصلاة',
        description: 'تنبيهات بدون صوت مخصص',
        importance: Importance.high,
      ),
    );
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!Platform.isAndroid) return true;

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
    if (!Platform.isAndroid) return true;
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
      if (Platform.isAndroid) {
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
        isAndroid: Platform.isAndroid,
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
    String? soundFileName,
  }) async {
    await _ensureInitialized();

    AndroidNotificationDetails? androidDetails;
    DarwinNotificationDetails? iosDetails;

    if (Platform.isAndroid) {
      final raw = soundFileName != null ? _rawName(soundFileName) : null;
      final channelId =
          raw != null ? 'prayer_channel_$raw' : 'prayer_reminder_channel';

      androidDetails = AndroidNotificationDetails(
        channelId,
        'مواقيت الصلاة',
        importance: Importance.max,
        priority: Priority.high,
        playSound: raw != null,
        sound: raw != null ? RawResourceAndroidNotificationSound(raw) : null,
      );

      iosDetails = const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
      );
    } else if (Platform.isIOS) {
      final sound = iosNotificationSoundFileName(soundFileName);

      iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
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
    await _reconciler.reconcileWith(() async {
      final pluginInitClock = Stopwatch()..start();
      await _ensureInitialized();
      _recordNotificationTiming('notification_plugin_init', pluginInitClock);
      final calculationPreferencesClock = Stopwatch()..start();
      final voice = prefs.getString(kPrayerVoiceKey) ?? 'mishary.mp3';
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
    _recordNotificationTiming('notification_reconciler_total', reconcileClock);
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
    final raw = _rawName(notification.soundFileName);
    final androidDetails = AndroidNotificationDetails(
      'prayer_channel_$raw',
      notification.isReminder ? 'تذكير' : 'أذان',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound(raw),
    );
    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
      sound: iosNotificationSoundFileName(notification.soundFileName),
    );
    final details = NotificationDetails(
      android: Platform.isAndroid ? androidDetails : null,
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

    final exact = Platform.isAndroid && await canScheduleExactAlarms();
    if (!exact) {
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

  /// Schedules one isolated test notification using the selected adhan channel.
  /// This is reachable only in a Debug build with an explicit Dart define.
  Future<void> scheduleDebugTestNotification({
    required String soundFileName,
  }) async {
    if (!kDebugMode || !prayerDebugNotificationTestEnabled) {
      throw StateError('Debug notification testing is not enabled');
    }
    await _ensureInitialized();
    final zone = tz.local;
    await schedule(PrayerNotification(
      id: 0x3fffffff,
      when: DateTime.now().toUtc().add(const Duration(seconds: 15)),
      zoneId: zone.name,
      title: 'اختبار إشعار الأذان',
      body: 'تنبيه اختباري فقط، وليس موعد صلاة حقيقيًا.',
      soundFileName: soundFileName,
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

  String _rawName(String fileName) => fileName.split('.').first;
}
