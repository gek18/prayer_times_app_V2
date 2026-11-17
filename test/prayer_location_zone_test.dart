import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_background_work.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_location_zone.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PrayerLocationZone.ensureDatabase();

  test('coordinate lookup returns IANA IDs in 19 global and border sites', () {
    const cases = <(String, double, double)>[
      ('Europe/Istanbul', 41.0082, 28.9784),
      ('Europe/Istanbul', 37.9333, 41.95),
      ('Europe/Berlin', 52.52, 13.405),
      ('Europe/London', 51.5074, -0.1278),
      ('Europe/Stockholm', 59.3293, 18.0686),
      ('Asia/Riyadh', 21.4225, 39.8262),
      ('Europe/London', 56.87, -5.45),
      ('America/Detroit', 42.3314, -83.0458),
      ('America/Argentina/Buenos_Aires', -34.6037, -58.3816),
      ('Australia/Sydney', -33.8688, 151.2093),
      ('America/Guayaquil', -0.1807, -78.4678),
      ('Europe/Stockholm', 67.8558, 20.2253),
      ('Europe/Zurich', 46.2044, 6.1432),
      ('Europe/Paris', 46.1944, 6.2378),
      ('America/Toronto', 42.3174, -83.0364),
      ('Australia/Brisbane', -27.4698, 153.0251),
      ('Australia/Sydney', -28.178, 153.54),
      ('Australia/Adelaide', -34.9285, 138.6007),
      ('America/Chicago', 41.8781, -87.6298),
    ];
    for (final (expected, latitude, longitude) in cases) {
      expect(PrayerLocationZone.forCoordinates(latitude, longitude), expected,
          reason: '$latitude,$longitude');
    }
  });

  test('more borders keep distinct named zones', () {
    expect(PrayerLocationZone.forCoordinates(50.8514, 5.6910),
        'Europe/Amsterdam'); // Maastricht
    expect(PrayerLocationZone.forCoordinates(50.7753, 6.0839),
        'Europe/Berlin'); // Aachen
    expect(PrayerLocationZone.forCoordinates(32.7157, -117.1611),
        'America/Los_Angeles'); // San Diego
    expect(PrayerLocationZone.forCoordinates(32.5149, -117.0382),
        'America/Tijuana');
  });

  test('local date and notification instant follow location, not device', () {
    tz.setLocalLocation(tz.getLocation('America/Detroit'));
    final place = PrayerLocationZone.fromVerifiedId(
        PrayerLocationZone.forCoordinates(-33.8688, 151.2093));
    final instant = DateTime.utc(2025, 6, 21, 14, 30);
    final atPlace = tz.TZDateTime.from(instant, place);
    final atDevice = tz.TZDateTime.from(instant, tz.local);
    expect((atPlace.year, atPlace.month, atPlace.day), (2025, 6, 22));
    expect((atDevice.year, atDevice.month, atDevice.day), (2025, 6, 21));
    const coordinates =
        PrayerCoordinates(-33.8688, 151.2093, countryCode: 'AU');
    final day = prayerTimesForDate(coordinates, atPlace, zoneId: place.name);
    final pending = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: instant,
      voice: 'mishary.mp3',
      preFajrReminder: false,
      zoneId: place.name,
    );
    expect(day.date, DateTime.utc(2025, 6, 22));
    expect(pending.where((n) => n.when == day.fajr), hasLength(1));
    expect(pending.first.zoneId, 'Australia/Sydney');
    expect(pending.first.when.isUtc, isTrue);
  });

  test('IANA historical rules change at local DST boundaries', () {
    final berlin = PrayerLocationZone.fromVerifiedId('Europe/Berlin');
    final detroit = PrayerLocationZone.fromVerifiedId('America/Detroit');
    final sydney = PrayerLocationZone.fromVerifiedId('Australia/Sydney');
    expect(tz.TZDateTime(berlin, 2025, 3, 29, 12).timeZoneOffset,
        const Duration(hours: 1));
    expect(tz.TZDateTime(berlin, 2025, 3, 30, 12).timeZoneOffset,
        const Duration(hours: 2));
    expect(tz.TZDateTime(berlin, 2025, 10, 25, 12).timeZoneOffset,
        const Duration(hours: 2));
    expect(tz.TZDateTime(berlin, 2025, 10, 26, 12).timeZoneOffset,
        const Duration(hours: 1));
    expect(tz.TZDateTime(detroit, 2025, 3, 8, 12).timeZoneOffset,
        const Duration(hours: -5));
    expect(tz.TZDateTime(detroit, 2025, 3, 9, 12).timeZoneOffset,
        const Duration(hours: -4));
    expect(tz.TZDateTime(sydney, 2025, 4, 5, 12).timeZoneOffset,
        const Duration(hours: 11));
    expect(tz.TZDateTime(sydney, 2025, 4, 6, 12).timeZoneOffset,
        const Duration(hours: 10));
  });

  test('legacy location migrates offline to atomic verified zone', () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': jsonEncode({
        'latitude': 42.3314,
        'longitude': -83.0458,
        'city': 'Detroit',
        'countryCode': 'US',
      }),
    });
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    final repository = LocationRepository();
    final loaded = await repository.loadCachedLocation();
    expect(loaded?.zoneId, 'America/Detroit');
    final prefs = await SharedPreferences.getInstance();
    final snapshot = jsonDecode(prefs.getString('cached_location_snapshot_v1')!)
        as Map<String, dynamic>;
    expect(snapshot['zoneId'], 'America/Detroit');
    expect((await repository.loadCachedLocation())?.zoneId, 'America/Detroit');
  });

  test('invalid saved zone is repaired from the same coordinates', () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': jsonEncode({
        'latitude': 42.3314,
        'longitude': -83.0458,
        'city': 'Detroit',
        'zoneId': 'Unknown/Zone',
      }),
    });
    final loaded = await LocationRepository().loadCachedLocation();
    expect(loaded?.zoneId, 'America/Detroit');
  });

  test('unresolved saved coordinate fails rather than using device zone',
      () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': jsonEncode({
        'latitude': 0.0,
        'longitude': -140.0,
        'city': 'Sea point',
      }),
    });
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    await expectLater(LocationRepository().loadCachedLocation(),
        throwsA(isA<PrayerLocationZoneFailure>()));
  });

  test('manual zone wins, then cached GPS zone returns on clearing', () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': jsonEncode({
        'latitude': -27.4698,
        'longitude': 153.0251,
        'city': 'Brisbane',
        'zoneId': 'Australia/Brisbane',
      }),
      'manual_location_snapshot_v1': jsonEncode({
        'latitude': -28.178,
        'longitude': 153.54,
        'city': 'Tweed Heads',
        'zoneId': 'Australia/Sydney',
        'isManual': true,
      }),
    });
    final repository = LocationRepository();
    expect((await repository.loadCachedLocation())?.zoneId, 'Australia/Sydney');
    await repository.clearManualLocation();
    expect(
        (await repository.loadCachedLocation())?.zoneId, 'Australia/Brisbane');
  });

  test('headless refresh can use saved zone without device GPS', () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': jsonEncode({
        'latitude': 42.3314,
        'longitude': -83.0458,
        'city': 'Detroit',
        'zoneId': 'America/Detroit',
        'countryCode': 'US',
      }),
    });
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    String? observedZone;
    final worker = PrayerBackgroundRefresh(
      refreshCachedNotifications: () async {
        final cached = await LocationRepository().loadCachedLocation();
        observedZone = cached?.zoneId;
        return cached != null;
      },
      recordResult: (_) async {},
    );
    expect(await worker.run(), isTrue);
    expect(observedZone, 'America/Detroit');
    expect(tz.local.name, 'Europe/Istanbul');
  });

  test('unresolved coordinate never silently uses device zone', () {
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    expect(() => PrayerLocationZone.forCoordinates(0, -140),
        throwsA(isA<PrayerLocationZoneFailure>()));
    expect(() => PrayerLocationZone.fromVerifiedId('Bad/Zone'),
        throwsA(isA<PrayerLocationZoneFailure>()));
  });
}
