import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'prayer_location_zone.dart';
import 'prayer_notification_reconciler.dart';
import 'prayer_sync_lock.dart';
import 'notification_service.dart';

const prayerRefreshWorkName = 'prayer_notification_window_refresh_v1';
const prayerRefreshTaskName = 'refresh_prayer_notification_window';
// Enqueued natively by NotificationRecoveryReceiver.
const prayerRefreshRecoveryTaskName =
    'refresh_prayer_notification_window_recovery';
const prayerRefreshDebugWorkName = 'prayer_notification_debug_once_v1';
const prayerRefreshDebugTaskName = 'refresh_prayer_notification_window_debug';
const prayerRefreshDiagnosticKey = 'prayer_refresh_last_result_v1';
const prayerRefreshWorkManagerDiagnosticKey =
    '${prayerRefreshDiagnosticKey}_workmanager';
const prayerRefreshDebugWorkerDiagnosticKey =
    '${prayerRefreshDiagnosticKey}_workmanager_debug_once';

abstract class PrayerPeriodicWorkGateway {
  Future<void> initialize(void Function() dispatcher);
  Future<void> register(PrayerPeriodicWorkSpec spec);
}

class PrayerPeriodicWorkSpec {
  const PrayerPeriodicWorkSpec();

  String get uniqueName => prayerRefreshWorkName;
  String get taskName => prayerRefreshTaskName;
  Duration get frequency => const Duration(hours: 12);
  Duration get initialDelay => const Duration(hours: 1);
  ExistingPeriodicWorkPolicy get existingWorkPolicy =>
      ExistingPeriodicWorkPolicy.update;
  BackoffPolicy get backoffPolicy => BackoffPolicy.exponential;
  Duration get backoffDelay => const Duration(minutes: 30);
}

class AndroidPrayerPeriodicWorkGateway implements PrayerPeriodicWorkGateway {
  @override
  Future<void> initialize(void Function() dispatcher) =>
      Workmanager().initialize(dispatcher);

  @override
  Future<void> register(PrayerPeriodicWorkSpec spec) =>
      Workmanager().registerPeriodicTask(
        spec.uniqueName,
        spec.taskName,
        frequency: spec.frequency,
        initialDelay: spec.initialDelay,
        existingWorkPolicy: spec.existingWorkPolicy,
        backoffPolicy: spec.backoffPolicy,
        backoffPolicyDelay: spec.backoffDelay,
      );
}

class PrayerBackgroundWorkRegistrar {
  PrayerBackgroundWorkRegistrar({PrayerPeriodicWorkGateway? gateway})
      : _gateway = gateway ?? AndroidPrayerPeriodicWorkGateway();

  final PrayerPeriodicWorkGateway _gateway;

  Future<void> registerAndroid() async {
    await _gateway.initialize(prayerBackgroundDispatcher);
    // UPDATE retains one unique work item while permitting later changes to
    // frequency/backoff without cancelling a running refresh.
    await _gateway.register(const PrayerPeriodicWorkSpec());
  }

  /// Schedules one Debug-only worker to verify the headless execution path.
  /// This one-off request does not replace or force the periodic job.
  Future<void> enqueueDebugWorkerOnce() async {
    if (!Platform.isAndroid ||
        !kDebugMode ||
        !prayerDebugNotificationTestEnabled) {
      throw StateError('Debug background testing is not enabled');
    }
    await Workmanager().registerOneOffTask(
      prayerRefreshDebugWorkName,
      prayerRefreshDebugTaskName,
      existingWorkPolicy: ExistingWorkPolicy.replace,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 30),
    );
  }
}

/// Headless entry point. This only replenishes future OS notifications.
@pragma('vm:entry-point')
void prayerBackgroundDispatcher() {
  final dispatcherClock = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  _logBackgroundTiming('binding_init', dispatcherClock.elapsedMilliseconds);
  final pluginRegistrantClock = Stopwatch()..start();
  DartPluginRegistrant.ensureInitialized();
  _logBackgroundTiming(
    'plugin_registration',
    pluginRegistrantClock.elapsedMilliseconds,
  );
  _logBackgroundTiming(
      'dispatcher_startup', dispatcherClock.elapsedMilliseconds);
  Workmanager().executeTask((taskName, _) async {
    final workerClock = Stopwatch()..start();
    final trigger = switch (taskName) {
      prayerRefreshTaskName => 'workmanager',
      prayerRefreshRecoveryTaskName => 'recovery',
      prayerRefreshDebugTaskName => 'workmanager_debug_once',
      _ => null,
    };
    if (trigger == null || !Platform.isAndroid) {
      _logBackgroundMessage('ignored_task=$taskName');
      return true;
    }
    _logBackgroundTiming(
        'task_callback_start', workerClock.elapsedMilliseconds);
    final succeeded = await PrayerBackgroundRefresh(trigger: trigger).run();
    _logBackgroundTiming('worker_total', workerClock.elapsedMilliseconds);
    return succeeded;
  });
}

typedef PrayerRefreshDiagnosticRecord = Map<String, Object?>;

class PrayerBackgroundRefresh {
  PrayerBackgroundRefresh({
    this.trigger = 'workmanager',
    Future<void> Function()? prepareTimezone,
    Future<bool> Function()? refreshCachedNotifications,
    Future<void> Function(PrayerRefreshDiagnosticRecord)? recordResult,
  })  : _prepareTimezone = prepareTimezone ??
            (() async => PrayerLocationZone.ensureDatabase()),
        _recordResult = recordResult ?? _saveResult,
        _persistSourceRecords = recordResult == null {
    _refreshCachedNotifications = refreshCachedNotifications ??
        () => NotificationService(onDiagnosticTiming: _recordTiming)
            .scheduleCachedNotifications();
  }

  final String trigger;
  final Future<void> Function() _prepareTimezone;
  late final Future<bool> Function() _refreshCachedNotifications;
  final Future<void> Function(PrayerRefreshDiagnosticRecord) _recordResult;
  final bool _persistSourceRecords;
  final Map<String, int> _timingsMs = <String, int>{};

  Future<bool> run() async {
    final totalClock = Stopwatch()..start();
    try {
      await _measureBackgroundStage<void>(
          'timezone_database', _prepareTimezone);
      final hasLocation = await _measureBackgroundStage<bool>(
        'cached_notification_refresh',
        _refreshCachedNotifications,
      );
      _recordTiming('refresh_total', totalClock.elapsedMilliseconds);
      await _recordSafely(hasLocation ? 'success' : 'no_location');
      return true;
    } catch (error) {
      final retryable = error is PrayerNotificationTransientFailure ||
          error is PrayerSyncLockTimeout ||
          error is IOException ||
          error is TimeoutException ||
          error is PlatformException;
      _logBackgroundMessage('refresh_failed=${error.runtimeType}');
      _recordTiming('refresh_failed_total', totalClock.elapsedMilliseconds);
      await _recordSafely(retryable ? 'retry' : 'invalid_state');
      return !retryable;
    }
  }

  Future<T> _measureBackgroundStage<T>(
    String phase,
    Future<T> Function() operation,
  ) async {
    if (!kDebugMode) return operation();
    final stopwatch = Stopwatch()..start();
    try {
      return await operation();
    } finally {
      _recordTiming(phase, stopwatch.elapsedMilliseconds);
    }
  }

  Future<void> _recordSafely(String result) async {
    final record = <String, Object?>{
      'attemptUtc': DateTime.now().toUtc().toIso8601String(),
      'result': result,
      'trigger': trigger,
      if (kDebugMode) 'timingsMs': Map<String, int>.unmodifiable(_timingsMs),
    };
    _logBackgroundMessage('result=$result trigger=$trigger');
    try {
      await _recordResult(record);
      final sourceRecordKey = _diagnosticKeyForTrigger(trigger);
      if (_persistSourceRecords && sourceRecordKey != null) {
        await _saveDiagnostic(sourceRecordKey, record);
      }
    } catch (error) {
      _logBackgroundMessage('diagnostic_write_failed=${error.runtimeType}');
    }
  }

  void _recordTiming(String phase, int elapsedMilliseconds) {
    _timingsMs[phase] = elapsedMilliseconds;
    _logBackgroundTiming(phase, elapsedMilliseconds);
  }

  static Future<void> _saveResult(
    PrayerRefreshDiagnosticRecord record,
  ) async {
    await _saveDiagnostic(prayerRefreshDiagnosticKey, record);
  }

  static Future<void> _saveDiagnostic(
    String key,
    PrayerRefreshDiagnosticRecord record,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(record));
  }
}

String? _diagnosticKeyForTrigger(String trigger) => switch (trigger) {
      'workmanager' => prayerRefreshWorkManagerDiagnosticKey,
      'workmanager_debug_once' => prayerRefreshDebugWorkerDiagnosticKey,
      'debug_ui' => '${prayerRefreshDiagnosticKey}_debug_ui',
      _ => null,
    };

void _logBackgroundTiming(String phase, int elapsedMilliseconds) {
  if (!kDebugMode) return;
  debugPrintSynchronously(
    'PRAYER_PERF source=background phase=$phase duration_ms=$elapsedMilliseconds',
  );
}

void _logBackgroundMessage(String message) {
  if (!kDebugMode) return;
  debugPrintSynchronously('PRAYER_PERF source=background $message');
}
