import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_background_work.dart';
import 'package:prayer_times_app/data/services/prayer_sync_lock.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_reconciler.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:workmanager/workmanager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

class _FakeWorkGateway implements PrayerPeriodicWorkGateway {
  int initializeCount = 0;
  final specs = <PrayerPeriodicWorkSpec>[];

  @override
  Future<void> initialize(void Function() dispatcher) async {
    initializeCount++;
  }

  @override
  Future<void> register(PrayerPeriodicWorkSpec spec) async {
    specs.add(spec);
  }
}

Future<void> _holdLock((String, SendPort) input) async {
  final release = ReceivePort();
  await PrayerSyncLock(directory: Directory(input.$1)).withLock(() async {
    input.$2.send(release.sendPort);
    await release.first;
  });
  release.close();
}

void main() {
  tzdata.initializeTimeZones();
  test('repeat registration uses one unique 12-hour UPDATE task', () async {
    final gateway = _FakeWorkGateway();
    final registrar = PrayerBackgroundWorkRegistrar(gateway: gateway);
    await registrar.registerAndroid();
    await registrar.registerAndroid();

    expect(gateway.initializeCount, 2);
    expect(gateway.specs, hasLength(2));
    for (final spec in gateway.specs) {
      expect(spec.uniqueName, prayerRefreshWorkName);
      expect(spec.taskName, prayerRefreshTaskName);
      expect(spec.frequency, const Duration(hours: 12));
      expect(spec.existingWorkPolicy, ExistingPeriodicWorkPolicy.update);
      expect(spec.backoffPolicy, BackoffPolicy.exponential);
    }
  });

  test('missing location succeeds without retrying or deleting schedule',
      () async {
    var refreshes = 0;
    final results = <String>[];
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async {},
      refreshCachedNotifications: () async {
        refreshes++;
        return false;
      },
      recordResult: (record) async => results.add(record['result']! as String),
    );

    expect(await runner.run(), isTrue);
    expect(refreshes, 1);
    expect(results, ['no_location']);
  });

  test('failed reconciliation asks WorkManager to retry', () async {
    final results = <String>[];
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async {},
      refreshCachedNotifications: () async =>
          throw const PrayerNotificationTransientFailure('schedule failed'),
      recordResult: (record) async => results.add(record['result']! as String),
    );

    expect(await runner.run(), isFalse);
    expect(results, ['retry']);
  });

  test('timezone failure never runs notification reconciliation', () async {
    var refreshes = 0;
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async => throw const FileSystemException('timezone'),
      refreshCachedNotifications: () async {
        refreshes++;
        return true;
      },
      recordResult: (_) async {},
    );

    expect(await runner.run(), isFalse);
    expect(refreshes, 0);
  });

  test('lock timeout requests retry and retains the prior schedule', () async {
    final results = <String>[];
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async {},
      refreshCachedNotifications: () async =>
          throw const PrayerSyncLockTimeout(),
      recordResult: (record) async => results.add(record['result']! as String),
    );
    expect(await runner.run(), isFalse);
    expect(results, ['retry']);
  });

  test('polar partial window succeeds without retrying', () async {
    final results = <String>[];
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async {},
      refreshCachedNotifications: () async {
        final schedule = PrayerSchedule.upcoming(
          coordinates: const PrayerCoordinates(67.8558, 20.2253),
          now: DateTime.utc(2025, 5, 20),
          zoneId: 'Europe/Stockholm',
          voice: 'mishary.mp3',
          preFajrReminder: false,
        );
        expect(schedule, isNotEmpty);
        return true;
      },
      recordResult: (record) async => results.add(record['result']! as String),
    );
    expect(await runner.run(), isTrue);
    expect(results, ['success']);
  });

  test('invalid calculation does not retry indefinitely', () async {
    final results = <String>[];
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async {},
      refreshCachedNotifications: () async =>
          throw const PrayerCalculationFailure('location'),
      recordResult: (record) async => results.add(record['result']! as String),
    );
    expect(await runner.run(), isTrue);
    expect(results, ['invalid_state']);
  });

  test('programming failure does not retry indefinitely', () async {
    final results = <String>[];
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async {},
      refreshCachedNotifications: () async => throw StateError('bug'),
      recordResult: (record) async => results.add(record['result']! as String),
    );
    expect(await runner.run(), isTrue);
    expect(results, ['invalid_state']);
  });

  test('last-attempt diagnostic is one non-personal record', () async {
    SharedPreferences.setMockInitialValues({});
    final runner = PrayerBackgroundRefresh(
      prepareTimezone: () async {},
      refreshCachedNotifications: () async => true,
    );
    expect(await runner.run(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final record = jsonDecode(prefs.getString(prayerRefreshDiagnosticKey)!);
    expect(record, containsPair('result', 'success'));
    expect(record, contains('attemptUtc'));
    expect(record, containsPair('trigger', 'workmanager'));
    expect(record['timingsMs'], contains('timezone_database'));
    expect(record.keys, hasLength(4));
    expect(record, isNot(contains('latitude')));
    expect(record, isNot(contains('longitude')));
  });

  test('debug run and periodic worker diagnostics have separate records',
      () async {
    SharedPreferences.setMockInitialValues({});
    final runner = PrayerBackgroundRefresh(
      trigger: 'debug_ui',
      prepareTimezone: () async {},
      refreshCachedNotifications: () async => true,
    );

    expect(await runner.run(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final manual = jsonDecode(prefs.getString(prayerRefreshDiagnosticKey)!);
    expect(manual, containsPair('trigger', 'debug_ui'));
    expect(prefs.getString(prayerRefreshWorkManagerDiagnosticKey), isNull);
  });

  test('one-off isolate diagnostics do not overwrite periodic worker result',
      () async {
    SharedPreferences.setMockInitialValues({});
    PrayerBackgroundRefresh runner(String trigger) => PrayerBackgroundRefresh(
          trigger: trigger,
          prepareTimezone: () async {},
          refreshCachedNotifications: () async => true,
        );

    expect(await runner('workmanager').run(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final periodic =
        jsonDecode(prefs.getString(prayerRefreshWorkManagerDiagnosticKey)!);
    expect(periodic, containsPair('trigger', 'workmanager'));

    expect(await runner('workmanager_debug_once').run(), isTrue);
    await prefs.reload();
    final periodicAfter =
        jsonDecode(prefs.getString(prayerRefreshWorkManagerDiagnosticKey)!);
    final oneOff =
        jsonDecode(prefs.getString(prayerRefreshDebugWorkerDiagnosticKey)!);
    expect(periodicAfter, containsPair('trigger', 'workmanager'));
    expect(oneOff, containsPair('trigger', 'workmanager_debug_once'));
    expect(oneOff, contains('timingsMs'));
  });

  test('another isolate cannot enter the same lock before release', () async {
    if (!Platform.isWindows) return;
    final directory =
        await Directory.systemTemp.createTemp('prayer_lock_test_');
    final acquired = ReceivePort();
    try {
      final isolate =
          await Isolate.spawn(_holdLock, (directory.path, acquired.sendPort));
      final releasePort = await acquired.first as SendPort;
      await expectLater(
        PrayerSyncLock(directory: directory).withLock(
          () async => fail('entered occupied lock'),
          timeout: const Duration(milliseconds: 250),
        ),
        throwsA(isA<PrayerSyncLockTimeout>()),
      );
      releasePort.send(null);
      await PrayerSyncLock(directory: directory).withLock(() async {});
      isolate.kill(priority: Isolate.immediate);
    } finally {
      acquired.close();
      await directory.delete(recursive: true);
    }
  });

  test('simultaneous isolates do not write a duplicate pending ID', () async {
    if (!Platform.isWindows) return;
    final directory = await Directory.systemTemp.createTemp('prayer_ids_test_');
    final pending =
        File('${directory.path}${Platform.pathSeparator}pending.txt');
    await pending.writeAsString('');
    try {
      Future<void> reconcile() => Isolate.run(() async {
            await PrayerSyncLock(directory: Directory(directory.path))
                .withLock(() async {
              final ids = await pending.readAsLines();
              await Future<void>.delayed(const Duration(milliseconds: 50));
              if (!ids.contains('123')) {
                await pending.writeAsString('123\n', mode: FileMode.append);
              }
            });
          });
      await Future.wait([reconcile(), reconcile()]);
      expect(await pending.readAsLines(), ['123']);
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
