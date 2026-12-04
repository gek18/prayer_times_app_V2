import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class FakeLocationRepository extends LocationRepository {
  FakeLocationRepository({LocationData? location})
      : location = location ??
            LocationData(
              latitude: 41.0082,
              longitude: 28.9784,
              city: 'إسطنبول',
              zoneId: 'Europe/Istanbul',
              countryCode: 'TR',
            );

  final LocationData location;
  Completer<LocationData>? pendingCurrent;
  final permissionRequests = <bool>[];

  @override
  Future<LocationData?> loadCachedLocation() async => location;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async {
    permissionRequests.add(requestPermission);
    final pending = pendingCurrent;
    if (pending != null) return pending.future;
    return location;
  }
}

class FakePrayerNotifications implements PrayerNotificationScheduler {
  final scheduledCoordinates = <PrayerCoordinates>[];

  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    scheduledCoordinates.add(coordinates);
  }
}

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
  testWidgets('view model uses location date when device is a day behind',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tz.setLocalLocation(tz.getLocation('America/Detroit'));
    final now = DateTime.utc(2025, 6, 21, 14, 30);
    final location = FakeLocationRepository(
      location: LocationData(
        latitude: -33.8688,
        longitude: 151.2093,
        city: 'Sydney',
        zoneId: 'Australia/Sydney',
        countryCode: 'AU',
        isManual: true,
      ),
    );
    final viewModel = PrayerViewModel(
      location,
      FakePrayerNotifications(),
      now: () => now,
    );
    for (var i = 0; i < 20 && viewModel.prayerTimes == null; i++) {
      await tester.pump();
    }
    expect(viewModel.prayerTimes?.date, DateTime.utc(2025, 6, 22));
    expect(viewModel.prayerTimes?.zoneId, 'Australia/Sydney');
    expect(viewModel.formatTime(viewModel.prayerTimes?.fajr), isNot('--:--'));
    await tester.pump(const Duration(milliseconds: 1));
    viewModel.dispose();
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
  });
  testWidgets('unresolved cached zone shows a correction state',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'manual_location_snapshot_v1':
          '{"latitude":0.0,"longitude":-140.0,"city":"Sea point","isManual":true}',
    });
    final viewModel = PrayerViewModel(
      LocationRepository(),
      FakePrayerNotifications(),
    );
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(viewModel.isLoading, isFalse);
    expect(viewModel.prayerTimes, isNull);
    expect(viewModel.errorMessage, contains('المنطقة الزمنية'));
    viewModel.dispose();
  });
  testWidgets('midnight recalculates visible times and refreshes notifications',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final siteZone = tz.getLocation('Europe/Istanbul');
    var now = tz.TZDateTime(siteZone, 2026, 6, 1, 23, 59);
    final midnight = tz.TZDateTime(siteZone, 2026, 6, 2);
    final coordinates = PrayerCoordinates(41.0082, 28.9784, countryCode: 'TR');
    expect(midnight.difference(now), const Duration(minutes: 1));
    expect(tz.TZDateTime.from(now, siteZone).day, 1);
    expect(tz.TZDateTime.from(midnight, siteZone).day, 2);

    final location = FakeLocationRepository();
    final notifications = FakePrayerNotifications();
    final viewModel = PrayerViewModel(
      location,
      notifications,
      now: () => now,
    );

    for (var i = 0; i < 20 && viewModel.prayerTimes == null; i++) {
      await tester.pump();
    }
    expect(
        viewModel.prayerTimes?.fajr,
        prayerTimesForDate(coordinates, DateTime.utc(2026, 6, 1),
                zoneId: siteZone.name)
            .fajr);
    final tomorrowFajr = prayerTimesForDate(
      coordinates,
      DateTime.utc(2026, 6, 2),
      zoneId: siteZone.name,
    ).fajr;
    expect(viewModel.timeUntilNextPrayer, tomorrowFajr.difference(now));
    final before = notifications.scheduledCoordinates.length;

    now = midnight;
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0;
        i < 20 && viewModel.prayerTimes?.date != DateTime.utc(2026, 6, 2);
        i++) {
      await tester.pump();
    }

    expect(
        viewModel.prayerTimes?.fajr,
        prayerTimesForDate(coordinates, DateTime.utc(2026, 6, 2),
                zoneId: siteZone.name)
            .fajr);
    expect(notifications.scheduledCoordinates.length, greaterThan(before));
    viewModel.dispose();
  });

  testWidgets('location date is independent of the device timezone',
      (tester) async {
    final originalLocalZone = tz.local;
    final instant = DateTime.utc(2026, 6, 1, 20, 59);
    final coordinates = PrayerCoordinates(41.0082, 28.9784, countryCode: 'TR');
    final expectedNextFajr = prayerTimesForDate(
      coordinates,
      DateTime.utc(2026, 6, 2),
      zoneId: 'Europe/Istanbul',
    ).fajr;
    final snapshots = <({DateTime? date, Duration untilNextPrayer})>[];

    try {
      for (final deviceZone in ['America/Detroit', 'Australia/Sydney']) {
        tz.setLocalLocation(tz.getLocation(deviceZone));
        SharedPreferences.setMockInitialValues({});
        final viewModel = PrayerViewModel(
          FakeLocationRepository(),
          FakePrayerNotifications(),
          now: () => instant,
        );
        for (var i = 0; i < 20 && viewModel.prayerTimes == null; i++) {
          await tester.pump();
        }
        snapshots.add((
          date: viewModel.prayerTimes?.date,
          untilNextPrayer: viewModel.timeUntilNextPrayer,
        ));
        await tester.pump(const Duration(milliseconds: 1));
        viewModel.dispose();
      }

      expect(snapshots, hasLength(2));
      expect(snapshots.map((snapshot) => snapshot.date),
          everyElement(DateTime.utc(2026, 6, 1)));
      expect(snapshots[0].untilNextPrayer, snapshots[1].untilNextPrayer);
      expect(
          snapshots[0].untilNextPrayer, expectedNextFajr.difference(instant));
    } finally {
      tz.setLocalLocation(originalLocalZone);
    }
  });

  testWidgets('settings refresh uses saved method before notification sync',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final notifications = FakePrayerNotifications();
    final viewModel = PrayerViewModel(
      FakeLocationRepository(),
      notifications,
      now: () => DateTime(2026, 6, 1, 12),
    );
    for (var i = 0; i < 20 && viewModel.prayerTimes == null; i++) {
      await tester.pump();
    }
    expect(viewModel.prayerTimes?.profile.method, PrayerMethod.turkey);
    final originalFajr = viewModel.prayerTimes!.fajr;
    final syncsBefore = notifications.scheduledCoordinates.length;
    await PrayerCalculationSettingsRepository().save(
      const PrayerCalculationPreferences(
        methodOverride: PrayerMethod.egyptian,
      ),
    );
    await viewModel.refreshNotifications();
    expect(viewModel.prayerTimes?.profile.method, PrayerMethod.egyptian);
    expect(viewModel.prayerTimes?.fajr, isNot(originalFajr));
    expect(notifications.scheduledCoordinates.length, greaterThan(syncsBefore));
    await tester.pump(const Duration(milliseconds: 1));
    viewModel.dispose();
  });

  testWidgets('permission recovery and overlapping resume share one refresh',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const timezoneChannel = MethodChannel('flutter_timezone');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      timezoneChannel,
      (call) async => 'Europe/Istanbul',
    );
    final location = FakeLocationRepository();
    final notifications = FakePrayerNotifications();
    final viewModel = PrayerViewModel(
      location,
      notifications,
      now: () => DateTime(2026, 6, 1, 12),
    );
    for (var i = 0; i < 20 && viewModel.prayerTimes == null; i++) {
      await tester.pump();
    }
    final before = notifications.scheduledCoordinates.length;
    location.permissionRequests.clear();
    location.pendingCurrent = Completer<LocationData>();

    final permissionRefresh = viewModel.refreshAfterPermissionChange();
    await tester.pump();
    viewModel.didChangeAppLifecycleState(AppLifecycleState.resumed);
    final overlappingPermissionRefresh =
        viewModel.refreshAfterPermissionChange();
    await tester.pump();
    expect(notifications.scheduledCoordinates.length, before);

    location.pendingCurrent!.complete(location.location);
    await tester.pump();
    await Future.wait([permissionRefresh, overlappingPermissionRefresh]);

    expect(notifications.scheduledCoordinates.length, before + 1);
    expect(location.permissionRequests, [false]);
    viewModel.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(timezoneChannel, null);
  });

  testWidgets('Ramadan countdown uses the displayed Saudi Isha instant',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.utc(2025, 3, 1, 16); // 19:00 in Makkah.
    final notifications = FakePrayerNotifications();
    final viewModel = PrayerViewModel(
      FakeLocationRepository(
        location: LocationData(
          latitude: 21.4225,
          longitude: 39.8262,
          city: 'مكة',
          zoneId: 'Asia/Riyadh',
          countryCode: 'SA',
          isManual: true,
        ),
      ),
      notifications,
      now: () => now,
    );
    for (var i = 0; i < 20 && viewModel.prayerTimes == null; i++) {
      await tester.pump();
    }
    final day = viewModel.prayerTimes!;
    expect(day.isha.difference(day.maghrib), const Duration(minutes: 120));
    expect(viewModel.nextPrayer, PrayerEvent.isha);
    expect(viewModel.timeUntilNextPrayer, day.isha.difference(now));
    expect(notifications.scheduledCoordinates, isNotEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    viewModel.dispose();
  });
}
