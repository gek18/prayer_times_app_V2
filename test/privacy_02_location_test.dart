import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_qiblah/flutter_qiblah.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_location_zone.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'prayer_viewmodel_refresh_test.dart'
    show FakeLocationRepository, FakePrayerNotifications;

Position _position(double latitude, double longitude) => Position(
      latitude: latitude,
      longitude: longitude,
      timestamp: DateTime.now(),
      accuracy: 1500, // approximate-location scale
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

/// Platform fake standing in for Android's coarse-only location provider.
class _CoarseGeolocator extends GeolocatorPlatform {
  bool servicesEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestResult = LocationPermission.whileInUse;
  Position current = _position(41.0082, 28.9784);
  int permissionRequests = 0;
  int currentReads = 0;
  LocationSettings? lastSettings;
  StreamController<Position>? positions;
  int positionListens = 0;
  int positionCancels = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => servicesEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return permission = requestResult;
  }

  @override
  Future<Position?> getLastKnownPosition(
          {bool forceLocationManager = false}) async =>
      null;

  @override
  Future<Position> getCurrentPosition(
      {LocationSettings? locationSettings}) async {
    currentReads++;
    lastSettings = locationSettings;
    return current;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    // Like the platform event channel: re-listenable, one native session each.
    positions ??= StreamController<Position>.broadcast(
      onListen: () => positionListens++,
      onCancel: () => positionCancels++,
    );
    return positions!.stream;
  }
}

LocationData _applied(double latitude, double longitude,
        {String city = 'Saved', bool isManual = false}) =>
    LocationData(
      latitude: latitude,
      longitude: longitude,
      city: city,
      zoneId: PrayerLocationZone.forCoordinates(latitude, longitude),
      isManual: isManual,
    );

/// Moves a coordinate north by [meters] (spherical approximation).
double _north(double latitude, double meters) => latitude + meters / 111195;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  late _CoarseGeolocator geolocator;
  late int reverseCalls;
  late LocationRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    geolocator = _CoarseGeolocator();
    GeolocatorPlatform.instance = geolocator;
    reverseCalls = 0;
    repository = LocationRepository(
      placemarkResolver: (_, __) async {
        reverseCalls++;
        return const [
          geocoding.Placemark(
            locality: 'Fresh',
            administrativeArea: 'Area',
            isoCountryCode: 'TR',
          ),
        ];
      },
    );
  });

  group('Android permission declarations', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final declarations = RegExp(r'<uses-permission\b[^>]*?/>', dotAll: true)
        .allMatches(manifest)
        .map((m) => m.group(0)!)
        .toList();
    String? declaration(String name) => declarations
        .where((d) => d.contains('android:name="android.permission.$name"'))
        .firstOrNull;

    test('FINE is removed from the merged manifest, COARSE is kept', () {
      expect(
          declaration('ACCESS_FINE_LOCATION'), contains('tools:node="remove"'),
          reason: 'flutter_qiblah contributes FINE; the app must remove it');
      expect(declaration('ACCESS_COARSE_LOCATION'), isNotNull);
      expect(
          declaration('ACCESS_COARSE_LOCATION'), isNot(contains('tools:node')));
    });

    test('no background location or location foreground service permission',
        () {
      expect(manifest, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
      expect(manifest, isNot(contains('FOREGROUND_SERVICE_LOCATION')));
      expect(
          declaration('FOREGROUND_SERVICE'), contains('tools:node="remove"'));
    });
  });

  group('approximate authorization', () {
    test('a coarse while-in-use grant resolves a location without prompting',
        () async {
      final location = await repository.resolveCurrentLocation(
          forceFresh: true, requestPermission: false);

      expect(geolocator.permissionRequests, 0);
      expect(geolocator.currentReads, 1);
      expect(geolocator.lastSettings?.accuracy, LocationAccuracy.medium,
          reason: 'balanced accuracy is served by approximate location');
      expect(location.latitude, 41.0082);
      expect(location.zoneId, 'Europe/Istanbul');
      expect(location.city, 'Fresh');
      expect(location.isManual, isFalse);
    });
  });

  group('denial and recovery', () {
    test('automatic checks never prompt and report denial', () async {
      geolocator.permission = LocationPermission.denied;
      await expectLater(
        repository.resolveCurrentLocation(requestPermission: false),
        throwsA(isA<LocationAccessFailure>().having(
            (f) => f.issue, 'issue', LocationAccessIssue.permissionDenied)),
      );
      expect(geolocator.permissionRequests, 0);
      expect(geolocator.currentReads, 0);
    });

    test('a refused prompt is reported, and a later grant recovers', () async {
      geolocator
        ..permission = LocationPermission.denied
        ..requestResult = LocationPermission.denied;
      await expectLater(
        repository.resolveCurrentLocation(forceFresh: true),
        throwsA(isA<LocationAccessFailure>().having(
            (f) => f.issue, 'issue', LocationAccessIssue.permissionDenied)),
      );
      expect(geolocator.permissionRequests, 1);

      geolocator.requestResult = LocationPermission.whileInUse;
      final location =
          await repository.resolveCurrentLocation(forceFresh: true);
      expect(geolocator.permissionRequests, 2);
      expect(location.zoneId, 'Europe/Istanbul');
    });

    test('permanent denial and disabled services keep their recovery states',
        () async {
      geolocator.permission = LocationPermission.deniedForever;
      await expectLater(
        repository.resolveCurrentLocation(forceFresh: true),
        throwsA(isA<LocationAccessFailure>().having((f) => f.issue, 'issue',
            LocationAccessIssue.permissionPermanentlyDenied)),
      );
      expect(geolocator.permissionRequests, 0);

      geolocator
        ..permission = LocationPermission.whileInUse
        ..servicesEnabled = false;
      await expectLater(
        repository.resolveCurrentLocation(forceFresh: true),
        throwsA(isA<LocationAccessFailure>().having(
            (f) => f.issue, 'issue', LocationAccessIssue.servicesDisabled)),
      );
    });
  });

  group('approximate fix reuse', () {
    const lat = 41.0082, lon = 28.9784;

    test('Android reuses the saved place across one diagonal 2 km grid step',
        () async {
      await repository.persistAppliedLocation(_applied(lat, lon));
      // One step north and one east on Android's ~2 km approximate grid.
      geolocator.current = _position(
          _north(lat, 2000), lon + 2000 / (111195 * 0.7547)); // cos(41°)
      expect(
          Geolocator.distanceBetween(lat, lon, geolocator.current.latitude,
              geolocator.current.longitude),
          inInclusiveRange(2800, 2900));

      final location = await repository.resolveCurrentLocation(
          oldLat: lat, oldLon: lon, requestPermission: false);

      expect(location.latitude, lat);
      expect(location.longitude, lon);
      expect(location.city, 'Saved');
      expect(reverseCalls, 0, reason: 'no geocoding request for jitter');
    });

    test('Android treats a move beyond the radius as a new location', () async {
      await repository.persistAppliedLocation(_applied(lat, lon));
      geolocator.current = _position(_north(lat, 3500), lon);

      final location = await repository.resolveCurrentLocation(
          oldLat: lat, oldLon: lon, requestPermission: false);

      expect(location.latitude, closeTo(_north(lat, 3500), 1e-9));
      expect(location.city, 'Fresh');
      expect(reverseCalls, 1);
    });

    test('iOS keeps the original 100 m reuse radius', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await repository.persistAppliedLocation(_applied(lat, lon));
        geolocator.current = _position(_north(lat, 150), lon);

        final location = await repository.resolveCurrentLocation(
            oldLat: lat, oldLon: lon, requestPermission: false);

        expect(location.city, 'Fresh');
        expect(reverseCalls, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('a nearby fix across a time-zone border is never reused', () async {
      // San Diego (America/Los_Angeles) and Tijuana (America/Tijuana).
      const usLat = 32.5450, borderLon = -117.0300, mxLat = 32.5370;
      expect(PrayerLocationZone.forCoordinates(usLat, borderLon),
          isNot(PrayerLocationZone.forCoordinates(mxLat, borderLon)));
      expect(Geolocator.distanceBetween(usLat, borderLon, mxLat, borderLon),
          lessThan(3000));
      await repository.persistAppliedLocation(_applied(usLat, borderLon));
      geolocator.current = _position(mxLat, borderLon);

      final location = await repository.resolveCurrentLocation(
          oldLat: usLat, oldLon: borderLon, requestPermission: false);

      expect(location.latitude, mxLat);
      expect(
          location.zoneId, PrayerLocationZone.forCoordinates(mxLat, borderLon));
      expect(reverseCalls, 1);
    });

    test('a manual location is never replaced by reuse', () async {
      await repository
          .persistAppliedLocation(_applied(lat, lon, isManual: true));
      geolocator.current = _position(_north(lat, 500), lon);

      final location = await repository.resolveCurrentLocation(
          oldLat: lat, oldLon: lon, requestPermission: false);

      expect(location.isManual, isFalse);
      expect(location.city, 'Fresh');
    });
  });

  group('prayer calculation with approximate coordinates', () {
    void expectClose(PrayerCoordinates exact, PrayerCoordinates approx,
        String zoneId, DateTime date, Duration bound) {
      final a = prayerTimesForDate(exact, date, zoneId: zoneId);
      final b = prayerTimesForDate(approx, date, zoneId: zoneId);
      for (final pair in [
        (a.fajr, b.fajr),
        (a.sunrise, b.sunrise),
        (a.dhuhr, b.dhuhr),
        (a.asr, b.asr),
        (a.maghrib, b.maghrib),
        (a.isha, b.isha),
      ]) {
        expect(pair.$1.difference(pair.$2).abs(), lessThanOrEqualTo(bound));
      }
    }

    test(
        'a 3 km displacement moves Istanbul times by at most one rounded minute',
        () {
      for (final date in [
        DateTime.utc(2026, 6, 21),
        DateTime.utc(2026, 12, 21)
      ]) {
        expectClose(
          PrayerCoordinates(41.0082, 28.9784, countryCode: 'TR'),
          PrayerCoordinates(_north(41.0082, 3000), 28.9784, countryCode: 'TR'),
          'Europe/Istanbul',
          date,
          // Times are minute-rounded, so a few seconds can flip one minute.
          const Duration(minutes: 1),
        );
      }
    });

    test('a 3 km displacement near Makkah keeps prayer times stable', () {
      expectClose(
        PrayerCoordinates(21.4225, 39.8262, countryCode: 'SA'),
        PrayerCoordinates(_north(21.4225, 3000), 39.8262, countryCode: 'SA'),
        'Asia/Riyadh',
        DateTime.utc(2026, 6, 21),
        // Times are minute-rounded, so a few seconds can flip one minute.
        const Duration(minutes: 1),
      );
    });
  });

  group('Android periodic refresh (no continuous location reads)', () {
    Future<PrayerViewModel> loaded(
        WidgetTester tester, FakeLocationRepository locations,
        [FakePrayerNotifications? notifications]) async {
      SharedPreferences.setMockInitialValues({});
      const timezoneChannel = MethodChannel('flutter_timezone');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          timezoneChannel, (_) async => 'Europe/Istanbul');
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(timezoneChannel, null));
      final vm = PrayerViewModel(
          locations, notifications ?? FakePrayerNotifications(),
          now: () => DateTime.utc(2026, 6, 1, 9));
      for (var i = 0; i < 20 && vm.prayerTimes == null; i++) {
        await tester.pump();
      }
      expect(vm.prayerTimes, isNotNull);
      return vm;
    }

    testWidgets(
        'Android 15-minute ticks recalculate without reading device location',
        (tester) async {
      final locations = FakeLocationRepository();
      final notifications = FakePrayerNotifications();
      final vm = await loaded(tester, locations, notifications);
      final startupReads = locations.permissionRequests.length;
      final startupSchedules = notifications.scheduledCoordinates.length;

      await tester.pump(const Duration(minutes: 15));
      await tester.pump();
      await tester.pump(const Duration(minutes: 15));
      await tester.pump();
      expect(locations.permissionRequests.length, startupReads);
      expect(notifications.scheduledCoordinates.length,
          greaterThan(startupSchedules),
          reason: 'ticks still recalculate and reschedule');
      expect(notifications.scheduledCoordinates.last.latitude, 41.0082,
          reason: 'from the saved location');

      vm.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(locations.permissionRequests.length, startupReads + 1,
          reason: 'returning to the app still refreshes once');
      expect(locations.permissionRequests.last, isFalse,
          reason: 'automatic refresh never prompts');
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('iOS keeps its periodic location check unchanged',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final locations = FakeLocationRepository();
        final vm = await loaded(tester, locations);
        final startupReads = locations.permissionRequests.length;

        await tester.pump(const Duration(minutes: 15));
        await tester.pump();
        expect(locations.permissionRequests.length, startupReads + 1);
        vm.dispose();
        await tester.pump(const Duration(milliseconds: 1));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('Qibla with an approximate fix', () {
    test('the dependency stream takes one fix, then stops location updates',
        () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      const compass = EventChannel('hemanthraj/flutter_compass');
      MockStreamHandlerEventSink? headings;
      messenger.setMockStreamHandler(
        compass,
        MockStreamHandler.inline(onListen: (_, sink) => headings = sink),
      );
      addTearDown(() => messenger.setMockStreamHandler(compass, null));

      final events = <QiblahDirection>[];
      final subscription = FlutterQiblah.qiblahStream.listen(events.add);
      await settle();
      expect(geolocator.positions, isNotNull);

      geolocator.positions!.add(_position(41.0082, 28.9784));
      headings!.success(<double>[0, 0, 1]);
      await settle();
      expect(geolocator.positionListens, 1);
      expect(geolocator.positionCancels, 1,
          reason: 'no continuous location stream after the first fix');
      expect(events, hasLength(1));
      expect(events.single.offset, closeTo(151.6, 0.2));

      headings!.success(<double>[90, 90, 1]);
      await settle();
      expect(events, hasLength(2), reason: 'compass keeps updating');
      expect(events.last.direction, 90);
      expect(events.last.offset, events.first.offset);
      await subscription.cancel();
      await settle();

      // Reopening the Qibla page reuses the cached dependency stream: one new
      // fix, then the location stream stops again.
      final reopened = <QiblahDirection>[];
      final second = FlutterQiblah.qiblahStream.listen(reopened.add);
      await settle();
      expect(geolocator.positionListens, 2);
      geolocator.positions!.add(_position(41.0082, 28.9784));
      headings!.success(<double>[10, 10, 1]);
      await settle();
      expect(reopened, isNotEmpty);
      expect(geolocator.positionCancels, 2);
      await second.cancel();

      FlutterQiblah().dispose();
    });
  });
}
