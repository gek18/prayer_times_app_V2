import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/notification_service.dart'
    show kPrayerVoiceKey, kPreFajrReminderEnabled;
import 'package:prayer_times_app/data/services/prayer_sync_lock.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The installed platform interface is used only for deterministic fault injection.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'prayer_viewmodel_refresh_test.dart' show FakePrayerNotifications;

class ImmediatePrayerSyncLock extends PrayerSyncLock {
  @override
  Future<T> withLock<T>(
    Future<T> Function() action, {
    Duration timeout = const Duration(seconds: 10),
  }) =>
      action();
}

class FaultSettingsStore extends SharedPreferencesStorePlatform {
  final data = <String, Object>{};
  final writes = <String>[];
  bool failRead = false;
  String? failKey;
  bool throwWrite = false;
  bool persistRejected = false;
  bool discardAccepted = false;
  bool failReadAfterWrite = false;
  Completer<void>? readGate;
  Completer<void>? writeGate;

  void install() {
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = this;
  }

  @override
  Future<Map<String, Object>> getAll() async {
    await readGate?.future;
    if (failRead || (failReadAfterWrite && writes.isNotEmpty)) {
      throw StateError('controlled storage read failure');
    }
    return Map.of(data);
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    writes.add(key);
    await writeGate?.future;
    if (key == failKey) {
      if (persistRejected) data[key] = value;
      if (throwWrite) throw StateError('controlled write failure');
      return false;
    }
    if (!discardAccepted) data[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async =>
      throw StateError('unexpected remove');
  @override
  Future<bool> clear() async => throw StateError('unexpected clear');
}

const storedManualLocation =
    '{"latitude":41.0082,"longitude":28.9784,"city":"Istanbul","zoneId":"Europe/Istanbul","countryCode":"TR","isManual":true}';

class ReadLocations extends LocationRepository {
  bool throwCached = false;
  int gpsReads = 0;
  @override
  Future<LocationData?> loadCachedLocation() async {
    if (throwCached) throw StateError('cached read failed');
    return super.loadCachedLocation();
  }

  @override
  Future<LocationData> resolveCurrentLocation(
      {double? oldLat,
      double? oldLon,
      bool forceFresh = false,
      bool requestPermission = true}) async {
    gpsReads++;
    throw StateError('GPS not expected');
  }
}

class CountingSettingsNotifications extends FakePrayerNotifications {
  int permissionRequests = 0;
  bool failSync = false;
  @override
  Future<bool> requestPermissions() async {
    permissionRequests++;
    return false;
  }

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    if (failSync) throw StateError('notification failure');
    await super.scheduleAllNotifications(coordinates);
  }
}

Future<void> saveDraft() => PrayerCalculationSettingsRepository(
      syncLock: ImmediatePrayerSyncLock(),
    ).saveAppSettings(
      voice: 'yasir.mp3',
      preFajrReminder: true,
      calculation:
          const PrayerCalculationPreferences(asrSchool: AsrSchool.hanafi),
    );

FaultSettingsStore seededSettingsStore() => FaultSettingsStore()
  ..data.addAll({
    'flutter.applied_location_snapshot_v1': storedManualLocation,
    'flutter.$kPrayerVoiceKey': 'mishary.mp3',
    'flutter.$kPreFajrReminderEnabled': false,
    'flutter.${PrayerCalculationSettingsRepository.key}':
        '{"methodOverride":"egyptian","asrSchool":"standard"}',
  });

TypeMatcher<SettingsPersistenceFailure> outcome(
        SettingsPersistenceOutcome value) =>
    isA<SettingsPersistenceFailure>()
        .having((e) => e.outcome, 'outcome', value);

Future<void> flushSettings(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(tzdata.initializeTimeZones);
  tearDown(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('D03 startup acquisition failure ends loading', (tester) async {
    final store = FaultSettingsStore()..failRead = true;
    store.install();
    final vm = PrayerViewModel(LocationRepository(), FakePrayerNotifications());
    try {
      await flushSettings(tester);
      expect(vm.isLoading, isFalse);
      expect(vm.errorMessage, isNotEmpty);
      expect(store.writes, isEmpty);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  test('D04 ordinary calculation save rejects false', () async {
    final store = FaultSettingsStore()
      ..failKey = 'flutter.${PrayerCalculationSettingsRepository.key}';
    store.install();
    await expectLater(
      PrayerCalculationSettingsRepository().save(
        const PrayerCalculationPreferences(asrSchool: AsrSchool.hanafi),
      ),
      throwsA(isA<CalculationSettingsPersistenceFailure>()),
    );
  });

  for (final failure in [
    'acquisition',
    'cached-read',
    'location-type',
    'calculation-type',
    'calculation-read'
  ]) {
    testWidgets(
        'D03 $failure recovers without GPS, writes or repeated permission',
        (tester) async {
      final store = seededSettingsStore();
      final locations = ReadLocations();
      final notifications = CountingSettingsNotifications();
      store.install();
      if (failure == 'acquisition') store.failRead = true;
      if (failure == 'cached-read') locations.throwCached = true;
      if (failure == 'location-type') {
        store.data['flutter.applied_location_snapshot_v1'] = 42;
      }
      if (failure == 'calculation-type') {
        store.data['flutter.${PrayerCalculationSettingsRepository.key}'] = true;
      }
      var readFails = failure == 'calculation-read';
      final vm = PrayerViewModel(locations, notifications,
          now: () => DateTime.utc(2026, 6, 1, 12),
          loadSettings: () async {
            if (readFails) throw StateError('calculation settings read');
            return PrayerCalculationSettingsRepository().load();
          });
      try {
        await flushSettings(tester);
        expect(vm.isLoading, isFalse);
        expect(vm.storageReadFailed, isTrue);
        expect(vm.dayResult, isNull);
        expect(locations.gpsReads, 0);
        expect(notifications.scheduledCoordinates, isEmpty);
        expect(store.writes, isEmpty);
        store.failRead = false;
        locations.throwCached = false;
        readFails = false;
        store.data['flutter.applied_location_snapshot_v1'] =
            storedManualLocation;
        store.data['flutter.${PrayerCalculationSettingsRepository.key}'] =
            '{"methodOverride":"egyptian"}';
        await vm.retryStorageRead();
        await flushSettings(tester);
        expect(vm.storageReadFailed, isFalse);
        expect(vm.dayResult!.profile.method, PrayerMethod.egyptian);
        expect(vm.city, 'Istanbul');
        expect(locations.gpsReads, 0);
        expect(notifications.permissionRequests, 0);
        expect(store.writes, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        vm.dispose();
        await tester.pump(const Duration(milliseconds: 1));
      }
    });
  }

  testWidgets(
      'D03 failed read after a day preserves it for explicit recovery only',
      (tester) async {
    final store = seededSettingsStore()..install();
    final locations = ReadLocations();
    final notifications = CountingSettingsNotifications();
    final vm = PrayerViewModel(locations, notifications,
        now: () => DateTime.utc(2026, 6, 1, 12));
    try {
      await flushSettings(tester);
      final previous = vm.dayResult;
      final count = notifications.scheduledCoordinates.length;
      store.failRead = true;
      await expectLater(vm.refreshNotifications(), throwsStateError);
      expect(vm.dayResult, same(previous));
      expect(vm.storageReadFailed, isTrue);
      expect(vm.isLoading, isFalse);
      await tester.pump(const Duration(minutes: 16));
      expect(locations.gpsReads, 0);
      expect(notifications.scheduledCoordinates.length, count);
      store.failRead = false;
      await vm.retryStorageRead();
      expect(vm.storageReadFailed, isFalse);
      expect(vm.currentLocationData!.city, 'Istanbul');
      expect(store.writes, isEmpty);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets(
      'D03 dispose while acquisition pending has no continuation side effects',
      (tester) async {
    final gate = Completer<void>();
    final store = seededSettingsStore()..readGate = gate;
    store.install();
    final notifications = CountingSettingsNotifications();
    final vm = PrayerViewModel(ReadLocations(), notifications);
    await flushSettings(tester);
    var updates = 0;
    vm.addListener(() => updates++);
    vm.dispose();
    gate.complete();
    await flushSettings(tester);
    expect(updates, 0);
    expect(store.writes, isEmpty);
    expect(notifications.scheduledCoordinates, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test(
      'D03 absent settings and documented malformed JSON keep read-only defaults',
      () async {
    final store = FaultSettingsStore()..install();
    final repo = PrayerCalculationSettingsRepository();
    expect((await repo.loadAppSettings()).voice, 'adhan_madinah');
    expect((await repo.load()).asrSchool, AsrSchool.standard);
    for (final raw in [
      'not-json',
      '[]',
      '{"asrSchool":"unknown","minuteOffsets":{"fajr":999}}'
    ]) {
      store.data['flutter.${PrayerCalculationSettingsRepository.key}'] = raw;
      expect((await repo.load()).asrSchool, AsrSchool.standard);
      expect((await repo.load()).minuteOffsets, isEmpty);
    }
    store.data['flutter.applied_location_snapshot_v1'] = 'not-json';
    expect(await LocationRepository().loadCachedLocation(), isNull);
    expect(store.writes, isEmpty);
  });

  testWidgets('D03 settings failure with absent location stops before GPS',
      (tester) async {
    final store = FaultSettingsStore()
      ..data['flutter.${PrayerCalculationSettingsRepository.key}'] = 42;
    store.install();
    final locations = ReadLocations();
    final vm = PrayerViewModel(locations, CountingSettingsNotifications());
    try {
      await flushSettings(tester);
      expect(vm.isLoading, isFalse);
      expect(vm.storageReadFailed, isTrue);
      expect(locations.gpsReads, 0);
      expect(store.writes, isEmpty);
      store.data['flutter.${PrayerCalculationSettingsRepository.key}'] = '{}';
      await vm.retryStorageRead();
      expect(vm.storageReadFailed, isFalse);
      expect(locations.gpsReads, 0);
      expect(vm.isLoading, isFalse);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  for (final key in [
    kPrayerVoiceKey,
    kPreFajrReminderEnabled,
    PrayerCalculationSettingsRepository.key
  ]) {
    for (final throws in [false, true]) {
      test(
          'D04 $key ${throws ? "throws" : "false"}: authoritative outcome and controlled retry',
          () async {
        final store = seededSettingsStore()
          ..failKey = 'flutter.$key'
          ..throwWrite = throws;
        store.install();
        await expectLater(
            saveDraft(),
            throwsA(outcome(key == kPrayerVoiceKey
                ? SettingsPersistenceOutcome.failed
                : SettingsPersistenceOutcome.partial)));
        expect(store.writes.last, 'flutter.$key');
        final loaded =
            await PrayerCalculationSettingsRepository().loadAppSettings();
        expect(loaded.calculation.asrSchool, AsrSchool.standard);
        expect(
            loaded.voice, key == kPrayerVoiceKey ? 'mishary.mp3' : 'yasir.mp3');
        expect(loaded.calculation.methodOverride, PrayerMethod.egyptian);
        store.failKey = null;
        await saveDraft();
        final after =
            await PrayerCalculationSettingsRepository().loadAppSettings();
        expect(after.voice, 'yasir.mp3');
        expect(after.preFajrReminder, isTrue);
        expect(after.calculation.asrSchool, AsrSchool.hanafi);
        expect(after.calculation.methodOverride, PrayerMethod.egyptian);
      });
    }
  }

  test('D04 accepted cache updates without host writes are confirmed failure',
      () async {
    final store = seededSettingsStore()..discardAccepted = true;
    store.install();
    await expectLater(
        saveDraft(), throwsA(outcome(SettingsPersistenceOutcome.failed)));
    expect((await SharedPreferences.getInstance()).getString(kPrayerVoiceKey),
        'mishary.mp3');
  });

  for (final throws in [false, true]) {
    test(
        'D04 rejected response with observed changes is never successful ($throws)',
        () async {
      final store = seededSettingsStore()
        ..failKey = 'flutter.${PrayerCalculationSettingsRepository.key}'
        ..persistRejected = true
        ..throwWrite = throws;
      store.install();
      await expectLater(
          saveDraft(), throwsA(outcome(SettingsPersistenceOutcome.partial)));
      expect((await PrayerCalculationSettingsRepository().load()).asrSchool,
          AsrSchool.hanafi);
      await expectLater(
          PrayerCalculationSettingsRepository().saveVerified(
              const PrayerCalculationPreferences(
                  asrSchool: AsrSchool.standard)),
          throwsA(isA<CalculationSettingsPersistenceFailure>()));
    });
  }

  testWidgets(
      'D04 indeterminate verification suspends current display and synchronization',
      (tester) async {
    final store = seededSettingsStore()..install();
    final notifications = CountingSettingsNotifications();
    final vm = PrayerViewModel(ReadLocations(), notifications,
        now: () => DateTime.utc(2026, 6, 1, 12));
    try {
      await flushSettings(tester);
      final before = notifications.scheduledCoordinates.length;
      store.failReadAfterWrite = true;
      await expectLater(vm.runSettingsUpdate(saveDraft),
          throwsA(outcome(SettingsPersistenceOutcome.indeterminate)));
      expect(vm.storageReadFailed, isTrue);
      expect(notifications.scheduledCoordinates.length, before);
      store.failReadAfterWrite = false;
      await vm.retryStorageRead();
      expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      expect(vm.storageReadFailed, isFalse);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  for (final failedSync in [false, true]) {
    testWidgets(
        'D04 partial write reconciles stored values with sync failure=$failedSync',
        (tester) async {
      final store = seededSettingsStore()..install();
      final notifications = CountingSettingsNotifications();
      final vm = PrayerViewModel(ReadLocations(), notifications,
          now: () => DateTime.utc(2026, 6, 1, 12));
      try {
        await flushSettings(tester);
        store.failKey = 'flutter.${PrayerCalculationSettingsRepository.key}';
        notifications.failSync = failedSync;
        await expectLater(
            vm.runSettingsUpdate(saveDraft),
            throwsA(outcome(SettingsPersistenceOutcome.partial).having(
                (e) => e.synchronizationFailed, 'sync failure', failedSync)));
        expect(vm.dayResult!.profile.asrSchool, AsrSchool.standard);
        expect(vm.dayResult!.profile.method, PrayerMethod.egyptian);
        expect(vm.notificationSyncPending, failedSync);
        expect(
            jsonDecode(store
                    .data['flutter.${PrayerCalculationSettingsRepository.key}']!
                as String)['asrSchool'],
            'standard');
      } finally {
        vm.dispose();
        await tester.pump(const Duration(milliseconds: 1));
      }
    });
  }
}
