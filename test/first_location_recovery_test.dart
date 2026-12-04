import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

const candidate = LocationData(
    latitude: 48.8566,
    longitude: 2.3522,
    city: 'Paris',
    countryCode: 'FR',
    zoneId: 'Europe/Paris',
    isManual: true);

const gpsCandidate = LocationData(
    latitude: 41.0082,
    longitude: 28.9784,
    city: 'Istanbul',
    countryCode: 'TR',
    zoneId: 'Europe/Istanbul');

class RecoveryRepository extends LocationRepository {
  LocationData? gps;
  String? failure;
  int writes = 0;
  int currentLocationRequests = 0;
  Completer<void>? persistence;
  Completer<LocationData>? pendingGps;
  @override
  Future<LocationData?> loadCachedLocation() async => null;
  @override
  Future<LocationData> resolveCurrentLocation(
      {double? oldLat,
      double? oldLon,
      bool forceFresh = false,
      bool requestPermission = true}) async {
    currentLocationRequests++;
    if (pendingGps != null) return pendingGps!.future;
    if (gps != null) return gps!;
    throw StateError('GPS permission denied');
  }

  @override
  Future<void> persistAppliedLocation(LocationData location) async {
    writes++;
    await persistence?.future;
    if (failure != null) throw LocationPersistenceFailure(failure!);
    await super.persistAppliedLocation(location);
  }

  @override
  Future<List<LocationData>> resolveManualLocationCandidates(
          String query) async =>
      [candidate];
}

class RecoveryNotifications implements PrayerNotificationScheduler {
  int schedules = 0;
  int permissionRequests = 0;
  bool fail = false;
  @override
  Future<bool> requestPermissions() async {
    permissionRequests++;
    return false;
  }

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    schedules++;
    if (fail) throw StateError('notification failure');
  }
}

Future<PrayerViewModel> initialize(WidgetTester tester, RecoveryRepository repo,
    RecoveryNotifications notifications,
    {Future<PrayerCalculationPreferences> Function()? loadSettings}) async {
  SharedPreferences.setMockInitialValues({'unrelated': 'preserve'});
  final vm = PrayerViewModel(repo, notifications,
      now: () => DateTime.utc(2026, 1, 1, 12),
      loadSettings:
          loadSettings ?? () async => const PrayerCalculationPreferences());
  activeModels.add(vm);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1));
  expect(vm.dayResult, isNull);
  return vm;
}

final activeModels = <PrayerViewModel>[];
void disposeVm(PrayerViewModel vm) {
  activeModels.remove(vm);
  vm.dispose();
}

void recoveryTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      for (final vm in activeModels.toList()) {
        disposeVm(vm);
      }
    }
  });
}

void main() {
  setUpAll(timezone_data.initializeTimeZones);
  recoveryTest(
      'D06 no cache and denied GPS permits manual first-location review',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repository = RecoveryRepository();
    final notifications = RecoveryNotifications();
    final vm = PrayerViewModel(repository, notifications,
        now: () => DateTime.utc(2026, 1, 1, 12),
        loadSettings: () async => const PrayerCalculationPreferences());
    activeModels.add(vm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(vm.dayResult, isNull);
    expect(vm.isLoading, isFalse);
    expect(repository.currentLocationRequests, 0);
    expect(notifications.permissionRequests, 0);
    final candidates = await vm.resolveManualLocationCandidates('Paris');
    await expectLater(vm.prepareLocationImpact(candidates.single), completes);
    expect(repository.currentLocationRequests, 0);
  });
  recoveryTest('GPS retry prepares and confirms first automatic location',
      (tester) async {
    final repo = RecoveryRepository();
    final n = RecoveryNotifications();
    final vm = await initialize(tester, repo, n);

    repo.gps = gpsCandidate;
    final preview = await vm
        .prepareLocationImpact(await vm.resolveCurrentLocationCandidate());
    expect(preview.isFirstLocation, isTrue);
    expect(preview.currentDay, isNull);
    expect(preview.currentLocation, isNull);
    expect(repo.writes, 0);
    expect((await vm.applyLocationImpact(preview)).status,
        LocationImpactApplyStatus.applied);
    expect(vm.isManualLocation, isFalse);
    expect(vm.dayResult!.zoneId, gpsCandidate.zoneId);
  });

  recoveryTest(
      'first confirmation persists exact candidate and authoritative settings',
      (tester) async {
    final repo = RecoveryRepository();
    final n = RecoveryNotifications();
    final vm = await initialize(tester, repo, n,
        loadSettings: () async => const PrayerCalculationPreferences(
            methodOverride: PrayerMethod.karachi,
            asrSchool: AsrSchool.hanafi,
            minuteOffsets: {PrayerEvent.fajr: 3}));

    final preview = await vm.prepareLocationImpact(candidate);
    expect(preview.currentMethodName, isNull);
    expect(preview.proposedDay.profile.method, PrayerMethod.karachi);
    expect(preview.proposedDay.profile.asrSchool, AsrSchool.hanafi);
    expect(vm.dayResult, isNull);
    expect((await vm.applyLocationImpact(preview)).status,
        LocationImpactApplyStatus.applied);
    final prefs = await SharedPreferences.getInstance();
    final stored = jsonDecode(prefs.getString('applied_location_snapshot_v1')!)
        as Map<String, dynamic>;
    expect(stored['latitude'], candidate.latitude);
    expect(stored['longitude'], candidate.longitude);
    expect(stored['zoneId'], candidate.zoneId);
    expect(stored['city'], candidate.city);
    expect(prefs.getString('unrelated'), 'preserve');
    expect(vm.dayResult!.coordinates.latitude, candidate.latitude);
    expect(vm.dayResult!.profile.method, PrayerMethod.karachi);
    for (final event in PrayerEvent.values) {
      expect(vm.dayResult!.timeFor(event), preview.proposedDay.timeFor(event));
    }
    expect(n.schedules, 1);
  });

  for (final invalid in [
    const LocationData(
        latitude: 91, longitude: 2.35, city: 'Invalid', zoneId: 'Europe/Paris'),
    const LocationData(
        latitude: 48.8566,
        longitude: 2.3522,
        city: 'Paris',
        zoneId: 'Europe/Istanbul'),
    const LocationData(
        latitude: 48.8566,
        longitude: 2.3522,
        city: ' ',
        zoneId: 'Europe/Paris'),
  ]) {
    recoveryTest(
        'invalid first candidate ${invalid.latitude}/${invalid.city}/${invalid.zoneId} is read-only',
        (tester) async {
      final repo = RecoveryRepository();
      final n = RecoveryNotifications();
      final vm = await initialize(tester, repo, n);
      await expectLater(vm.prepareLocationImpact(invalid),
          throwsA(isA<LocationCandidateFailure>()));
      expect(repo.writes, 0);
      expect(n.schedules, 0);
      expect(vm.dayResult, isNull);
    });
  }

  for (final code in ['write_not_verified', 'verification_indeterminate']) {
    recoveryTest('first persistence $code never publishes success',
        (tester) async {
      final repo = RecoveryRepository()..failure = code;
      final n = RecoveryNotifications();
      final vm = await initialize(tester, repo, n);
      final preview = await vm.prepareLocationImpact(candidate);
      expect((await vm.applyLocationImpact(preview)).status,
          LocationImpactApplyStatus.rejected);
      expect(vm.dayResult, isNull);
      expect(vm.currentLocationData, isNull);
      expect(n.schedules, 0);
      expect(vm.errorMessage, isNotEmpty);
      expect(
          (await SharedPreferences.getInstance())
              .getString('applied_location_snapshot_v1'),
          isNull);
    });
  }

  recoveryTest(
      'resume before first location review does not request GPS automatically',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_timezone'),
            (_) async => 'Europe/Istanbul');
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_timezone'), null));
    final repo = RecoveryRepository();
    final n = RecoveryNotifications();
    final vm = await initialize(tester, repo, n);
    final first = await vm.prepareLocationImpact(candidate);
    vm.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(repo.currentLocationRequests, 0);
    expect(repo.writes, 0);
    final result = await vm.applyLocationImpact(first);
    expect(result.status, LocationImpactApplyStatus.applied);
    expect(vm.city, candidate.city);
    expect(repo.writes, 1);
    expect(repo.currentLocationRequests, 0);
  });

  recoveryTest('duplicate and competing first confirmations cannot both commit',
      (tester) async {
    final repo = RecoveryRepository();
    final n = RecoveryNotifications();
    final vm = await initialize(tester, repo, n);
    final first = await vm.prepareLocationImpact(candidate);
    final other = await vm.prepareLocationImpact(gpsCandidate);
    repo.persistence = Completer<void>();
    final pending = vm.applyLocationImpact(first);
    await tester.pump();
    expect((await vm.applyLocationImpact(first)).status,
        LocationImpactApplyStatus.rejected);
    expect((await vm.applyLocationImpact(other)).status,
        LocationImpactApplyStatus.rejected);
    repo.persistence!.complete();
    expect((await pending).status, LocationImpactApplyStatus.applied);
    expect((await vm.applyLocationImpact(other)).status,
        LocationImpactApplyStatus.reviewRequired);
    expect(repo.writes, 1);
    expect(vm.city, candidate.city);
  });

  recoveryTest(
      'first location notification failure preserves saved state and retry recovery',
      (tester) async {
    final repo = RecoveryRepository();
    final n = RecoveryNotifications()..fail = true;
    final vm = await initialize(tester, repo, n);
    final first = await vm.prepareLocationImpact(candidate);
    expect((await vm.applyLocationImpact(first)).status,
        LocationImpactApplyStatus.appliedWithNotificationWarning);
    expect(vm.dayResult, isNotNull);
    expect(vm.notificationSyncPending, isTrue);
    expect(
        (await SharedPreferences.getInstance())
            .getString('applied_location_snapshot_v1'),
        isNotNull);
    n.fail = false;
    await vm.refreshNotifications();
    expect(vm.notificationSyncPending, isFalse);
    expect(repo.writes, 1);
  });

  recoveryTest('changed settings require fresh first-location review',
      (tester) async {
    var prefs = const PrayerCalculationPreferences();
    final repo = RecoveryRepository();
    final n = RecoveryNotifications();
    final vm =
        await initialize(tester, repo, n, loadSettings: () async => prefs);

    final first = await vm.prepareLocationImpact(candidate);
    prefs = const PrayerCalculationPreferences(
        methodOverride: PrayerMethod.karachi);
    final result = await vm.applyLocationImpact(first);
    expect(result.status, LocationImpactApplyStatus.reviewRequired);
    expect(result.updatedPreview!.isFirstLocation, isTrue);
    expect(result.updatedPreview!.proposedDay.profile.method,
        PrayerMethod.karachi);
    expect(repo.writes, 0);
  });

  recoveryTest(
      'disposed view model rejects pending preparation and publishes no state',
      (tester) async {
    final settings = Completer<PrayerCalculationPreferences>();
    final repo = RecoveryRepository();
    final n = RecoveryNotifications();
    final vm =
        await initialize(tester, repo, n, loadSettings: () => settings.future);
    var publications = 0;
    vm.addListener(() => publications++);
    final preview = vm.prepareLocationImpact(candidate);
    final assertion =
        expectLater(preview, throwsA(isA<LocationCandidateFailure>()));
    disposeVm(vm);
    settings.complete(const PrayerCalculationPreferences());
    await assertion;
    expect(publications, 0);
    expect(repo.writes, 0);
  });

  recoveryTest(
      'disposal during first persistence does not publish or schedule stale UI',
      (tester) async {
    final repo = RecoveryRepository();
    final n = RecoveryNotifications();
    final vm = await initialize(tester, repo, n);
    final first = await vm.prepareLocationImpact(candidate);
    repo.persistence = Completer<void>();
    final pending = vm.applyLocationImpact(first);
    await tester.pump();
    var publications = 0;
    vm.addListener(() => publications++);
    disposeVm(vm);
    repo.persistence!.complete();
    expect((await pending).status, LocationImpactApplyStatus.rejected);
    expect(vm.dayResult, isNull);
    expect(publications, 0);
    expect(n.schedules, 0);
    // A completed persistence is not rolled back by disposal.
    expect(
        (await SharedPreferences.getInstance())
            .getString('applied_location_snapshot_v1'),
        isNotNull);
  });
}
