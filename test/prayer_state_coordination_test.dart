import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'prayer_viewmodel_refresh_test.dart'
    show FakeLocationRepository, FakePrayerNotifications;

const london = LocationData(
    latitude: 51.5072,
    longitude: -0.1276,
    city: 'London',
    countryCode: 'GB',
    zoneId: 'Europe/London',
    isManual: true);

class HeldLocation extends FakeLocationRepository {
  bool fail = false;
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {
    entered.complete();
    await release.future;
    if (fail) throw const LocationPersistenceFailure('injected');
  }
}

class BarrierNotifications extends FakePrayerNotifications {
  Completer<void>? barrier;
  int active = 0;
  int maximum = 0;
  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    active++;
    if (active > maximum) maximum = active;
    await barrier?.future;
    scheduledCoordinates.add(coordinates);
    active--;
  }
}

class HeldGps extends FakeLocationRepository {
  Completer<LocationData>? barrier;
  @override
  Future<LocationData> resolveCurrentLocation(
          {double? oldLat, double? oldLon, bool forceFresh = false, bool requestPermission = true}) async =>
      await barrier?.future ?? location;
  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {}
}

void main() {
  testWidgets('location midnight publication uses destination date immediately',
      (tester) async {
    tzdata.initializeTimeZones();
    SharedPreferences.setMockInitialValues({});
    var now = DateTime.utc(2026, 1, 1, 23, 59);
    final repo = HeldLocation();
    final vm = PrayerViewModel(repo, BarrierNotifications(), now: () => now);
    for (var i = 0; i < 30; i++) {
      await tester.pump();
    }
    final published = <DateTime>[];
    vm.addListener(() {
      if (vm.dayResult?.zoneId == 'Europe/London') {
        published.add(vm.dayResult!.date);
      }
    });
    final apply = vm.applyLocationCandidate(london);
    await tester.pump();
    now = DateTime.utc(2026, 1, 2, 0, 1);
    await tester.pump(const Duration(seconds: 1));
    repo.release.complete();
    await apply;
    await vm.refreshNotifications();
    expect(published, isNotEmpty);
    expect(published, everyElement(DateTime.utc(2026, 1, 2)));
    vm.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_timezone'),
            (_) async => 'Europe/Istanbul');
  });
  setUp(() {
    tzdata.initializeTimeZones();
    SharedPreferences.setMockInitialValues({});
  });
  testWidgets('refresh during location persistence waits and uses new context',
      (tester) async {
    final repo = HeldLocation();
    final notifications = FakePrayerNotifications();
    final vm = PrayerViewModel(repo, notifications,
        now: () => DateTime.utc(2026, 6, 1, 12));

    for (var i = 0; i < 30; i++) {
      await tester.pump();
    }
    final apply = vm.applyLocationCandidate(london);
    await tester.pump();
    expect(repo.entered.isCompleted, isTrue);
    var refreshed = false;
    final refresh = vm.refreshNotifications().then((_) => refreshed = true);
    await tester.pump();
    final completedBeforeRelease = refreshed;
    repo.release.complete();
    await apply;
    await refresh;
    expect(completedBeforeRelease, isFalse,
        reason: 'refresh must not be silently dropped');
    expect(vm.dayResult!.zoneId, 'Europe/London');
    expect(notifications.scheduledCoordinates.last.latitude, london.latitude);
    expect(vm.dayResult!.profile.method, PrayerMethod.muslimWorldLeague);
    vm.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  for (final mode in ['method', 'location', 'settings', 'dispose']) {
    testWidgets('active refresh serializes $mode and notification context',
        (tester) async {
      final notifications = BarrierNotifications();
      final repo = HeldLocation();
      final vm = PrayerViewModel(repo, notifications,
          now: () => DateTime.utc(2026, 6, 1, 12));
      for (var i = 0; i < 30; i++) {
        await tester.pump();
      }
      final preview =
          await vm.prepareCalculationMethodImpact(PrayerMethod.egyptian);
      final barrier = Completer<void>();
      notifications.barrier = barrier;
      final refresh = vm.refreshNotifications();
      await tester.pump();
      Future<Object?>? operation;
      var wrote = false;
      if (mode == 'method') {
        operation = vm.applyCalculationMethodImpact(preview);
      }
      if (mode == 'location') operation = vm.applyLocationCandidate(london);
      if (mode == 'settings') {
        operation = vm.runSettingsUpdate(() async {
          wrote = true;
          await PrayerCalculationSettingsRepository().save(
              const PrayerCalculationPreferences(
                  methodOverride: PrayerMethod.karachi));
        });
      }
      if (mode == 'dispose') vm.dispose();
      await tester.pump();
      expect(repo.entered.isCompleted, isFalse);
      expect(wrote, isFalse);
      notifications.barrier = null;
      barrier.complete();
      await refresh;
      if (mode == 'location') {
        await tester.pump();
        repo.release.complete();
      }
      final result = await operation;
      if (mode == 'method') {
        expect((result as CalculationMethodApplyResult).status,
            CalculationMethodApplyStatus.reviewRequired);
        expect(vm.dayResult!.profile.method, PrayerMethod.turkey);
      }
      if (mode == 'settings') {
        expect(vm.dayResult!.profile.method, PrayerMethod.karachi);
        expect(
            (await PrayerCalculationSettingsRepository().load()).methodOverride,
            PrayerMethod.karachi);
      }
      if (mode == 'location') {
        expect(vm.dayResult!.zoneId, london.zoneId);
        expect(
            notifications.scheduledCoordinates.last.latitude, london.latitude);
      }
      expect(notifications.maximum, 1);
      if (mode != 'dispose') vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });
  }

  for (final failure in [
    'none',
    'write_not_verified',
    'verification_indeterminate',
    'exception'
  ]) {
    testWidgets(
        'method persistence $failure drains rollover and resume requests',
        (tester) async {
      final saved = Completer<void>();
      var now = DateTime.utc(2026, 6, 1, 20, 59);
      var prefs = const PrayerCalculationPreferences();
      var saving = false;
      final notifications = BarrierNotifications();
      final vm = PrayerViewModel(
          FakeLocationRepository(
              location: const LocationData(
                  latitude: 41.0082,
                  longitude: 28.9784,
                  city: 'Istanbul',
                  countryCode: 'TR',
                  zoneId: 'Europe/Istanbul',
                  isManual: true)),
          notifications,
          now: () => now,
          loadSettings: () async => prefs,
          saveSettings: (next) async {
            saving = true;
            await saved.future;
            if (failure == 'exception') throw StateError('injected');
            if (failure != 'none') {
              throw CalculationSettingsPersistenceFailure(failure);
            }
            prefs = next;
          });
      for (var i = 0; i < 30; i++) {
        await tester.pump();
      }
      final preview =
          await vm.prepareCalculationMethodImpact(PrayerMethod.egyptian);
      final apply = vm.applyCalculationMethodImpact(preview);
      await tester.pump();
      expect(saving, isTrue);
      now = DateTime.utc(2026, 6, 1, 21, 1);
      for (var i = 0; i < 5; i++) {
        vm.didChangeAppLifecycleState(AppLifecycleState.resumed);
      }
      await tester.pump(const Duration(seconds: 1));
      var done = false;
      final refresh = vm.refreshNotifications().then((_) => done = true);
      await tester.pump();
      expect(done, isFalse);
      saved.complete();
      await apply;
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      await refresh;
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      expect(vm.dayResult!.date, DateTime.utc(2026, 6, 2));
      expect(vm.dayResult!.profile.method,
          prefs.methodOverride ?? PrayerMethod.turkey);
      expect(vm.dayResult!.zoneId, 'Europe/Istanbul');
      expect(notifications.maximum, 1);
      expect(vm.nextPrayerTime, isNotNull);
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });
  }

  for (final fail in [false, true]) {
    testWidgets('location persistence failure=$fail drains coalesced requests',
        (tester) async {
      final repo = HeldLocation()..fail = fail;
      final notifications = BarrierNotifications();
      final vm = PrayerViewModel(repo, notifications,
          now: () => DateTime.utc(2026, 6, 1, 12));
      for (var i = 0; i < 30; i++) {
        await tester.pump();
      }
      final preview =
          await vm.prepareCalculationMethodImpact(PrayerMethod.egyptian);
      final before = notifications.scheduledCoordinates.length;
      final apply = vm.applyLocationCandidate(london);
      await tester.pump();
      final refreshes = [
        for (var i = 0; i < 20; i++) vm.refreshNotifications()
      ];
      final conflicting = await vm.applyCalculationMethodImpact(preview);
      expect(conflicting.status, CalculationMethodApplyStatus.rejected);
      repo.release.complete();
      await apply;
      await Future.wait(refreshes);
      expect(vm.dayResult!.zoneId, fail ? 'Europe/Istanbul' : 'Europe/London');
      expect(notifications.scheduledCoordinates.last.latitude,
          fail ? 41.0082 : london.latitude);
      expect(notifications.scheduledCoordinates.length - before, fail ? 1 : 2);
      expect(notifications.maximum, 1);
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });
  }

  testWidgets(
      'preparation exception releases pending refresh and disposal blocks publication',
      (tester) async {
    Completer<void>? loadBarrier;
    var fail = false;
    final vm = PrayerViewModel(FakeLocationRepository(), BarrierNotifications(),
        loadSettings: () async {
          await loadBarrier?.future;
          if (fail) {
            fail = false;
            throw StateError('injected');
          }
          return const PrayerCalculationPreferences();
        },
        now: () => DateTime.utc(2026, 6, 1, 12));
    for (var i = 0; i < 30; i++) {
      await tester.pump();
    }
    loadBarrier = Completer<void>();
    final apply = vm.applyLocationCandidate(london);
    await tester.pump();
    final refresh = vm.refreshNotifications();
    fail = true;
    final gate = loadBarrier;
    loadBarrier = null;
    gate.complete();
    expect(await apply, LocationApplicationResult.rejected);
    await refresh;
    expect(vm.dayResult!.zoneId, 'Europe/Istanbul');
    final before = vm.dayResult;
    loadBarrier = Completer<void>();
    final lateRefresh = vm.refreshNotifications();
    await tester.pump();
    vm.dispose();
    loadBarrier.complete();
    await lateRefresh;
    expect(identical(vm.dayResult, before), isTrue);
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
      'automatic GPS result completes before queued method review revalidation',
      (tester) async {
    final repo = HeldGps();
    final notifications = BarrierNotifications();
    final vm = PrayerViewModel(repo, notifications,
        now: () => DateTime.utc(2026, 6, 1, 12));
    for (var i = 0; i < 30; i++) {
      await tester.pump();
    }
    final preview =
        await vm.prepareCalculationMethodImpact(PrayerMethod.egyptian);
    repo.barrier = Completer<LocationData>();
    vm.didChangeAppLifecycleState(AppLifecycleState.resumed);
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    final apply = vm.applyCalculationMethodImpact(preview);
    await tester.pump();
    expect(vm.dayResult!.zoneId, 'Europe/Istanbul');
    repo.barrier!.complete(london);
    final result = await apply;
    expect(result.status, CalculationMethodApplyStatus.reviewRequired);
    expect(vm.dayResult!.zoneId, 'Europe/London');
    expect(vm.dayResult!.profile.method, PrayerMethod.muslimWorldLeague);
    expect(result.updatedPreview!.currentDay.zoneId, 'Europe/London');
    expect(notifications.scheduledCoordinates.last.latitude, london.latitude);
    expect(notifications.maximum, 1);
    vm.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
