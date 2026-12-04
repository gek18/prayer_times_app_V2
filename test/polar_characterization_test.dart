import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../tool/3b3c_polar_audit.dart' as audit;

class _FixedLocation extends LocationRepository {
  _FixedLocation(this.location);

  final LocationData location;

  @override
  Future<LocationData?> loadCachedLocation() async => location;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async =>
      location;
}

class _NoopNotifications implements PrayerNotificationScheduler {
  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {}
}

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));

  test('twilight disappears before sunrise and sunset in both hemispheres', () {
    final berlin = audit.sites.firstWhere((site) => site.name == 'Berlin');
    expect(
        audit.rawState(berlin, DateTime.utc(2025, 5, 17)), 'solar_fajr_isha');
    expect(audit.rawState(berlin, DateTime.utc(2025, 5, 18)),
        'solar_no_fajr_isha');
    expect(audit.rawState(berlin, DateTime.utc(2025, 5, 23)),
        'solar_no_fajr_no_isha');
    expect(audit.rawState(berlin, DateTime.utc(2025, 7, 21)),
        'solar_no_fajr_isha');
    expect(
        audit.rawState(berlin, DateTime.utc(2025, 7, 26)), 'solar_fajr_isha');

    final ushuaia = audit.sites.firstWhere((site) => site.name == 'Ushuaia');
    expect(
        audit.rawState(ushuaia, DateTime.utc(2025, 6, 21)), 'solar_fajr_isha');
    expect(audit.rawState(ushuaia, DateTime.utc(2025, 12, 21)),
        'solar_no_fajr_no_isha');
  });

  test('current seventh rule clips existing astronomical twilight', () {
    final site = audit.sites.firstWhere((item) => item.name == 'Berlin');
    final date = DateTime.utc(2025, 3, 20);
    final coordinates = PrayerCoordinates(site.lat, site.lon);
    final current = prayerTimesForDate(coordinates, date, zoneId: site.zone);
    final naturalFajr = audit.rawTwilight(site, date, 18, afterTransit: false)!;
    final naturalIsha = audit.rawTwilight(site, date, 17, afterTransit: true)!;
    expect(current.fajr.isAfter(naturalFajr), isTrue);
    expect(current.isha.isBefore(naturalIsha), isTrue);
    expect(current.sunrise.isAfter(current.fajr), isTrue);
    expect(current.maghrib.isBefore(current.isha), isTrue);
  });

  test('polar solstices fail without publishing fabricated sunrise or sunset',
      () {
    for (final name in ['Kiruna', 'Tromso', 'Longyearbyen', 'McMurdo']) {
      final site = audit.sites.firstWhere((item) => item.name == name);
      for (final date in [
        DateTime.utc(2025, 6, 21),
        DateTime.utc(2025, 12, 21),
      ]) {
        expect(audit.rawState(site, date), 'no_sunrise_or_sunset',
            reason: '$name $date');
        expect(
          () => prayerTimesForDate(PrayerCoordinates(site.lat, site.lon), date,
              zoneId: site.zone),
          throwsA(isA<PrayerCalculationFailure>().having(
              (failure) => failure.code, 'code', 'unresolved_solar_day')),
          reason: '$name $date',
        );
      }
    }
  });

  test('near Antarctic transition, finite solar signs still fail ordering', () {
    final site = audit.sites.firstWhere((item) => item.name == 'McMurdo');
    final date = DateTime.utc(2025, 4, 20);
    expect(audit.rawState(site, date), 'solar_fajr_isha');
    expect(
      () => prayerTimesForDate(PrayerCoordinates(site.lat, site.lon), date,
          zoneId: site.zone),
      throwsA(isA<PrayerCalculationFailure>()
          .having((failure) => failure.code, 'code', 'order')),
    );
  });

  test('notification window retains previous civil date Isha in Reykjavik', () {
    final site = audit.sites.firstWhere((item) => item.name == 'Reykjavik');
    final zone = tz.getLocation(site.zone);
    final coordinates = PrayerCoordinates(site.lat, site.lon);
    final previous = prayerTimesForDate(coordinates, DateTime.utc(2025, 6, 21),
        zoneId: site.zone);
    final ishaLocal = tz.TZDateTime.from(previous.isha, zone);
    expect((ishaLocal.year, ishaLocal.month, ishaLocal.day), (2025, 6, 22));
    final afterMidnight = tz.TZDateTime(zone, 2025, 6, 22, 0, 10);
    expect(previous.isha.isAfter(afterMidnight), isTrue);
    final upcoming = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: afterMidnight,
      voice: 'mishary.mp3',
      preFajrReminder: false,
      zoneId: site.zone,
    );
    final isha = upcoming
        .singleWhere((notification) => notification.when == previous.isha);
    expect(isha.eventIds.single, startsWith('2025-06-21|isha|'));
  });

  testWidgets('countdown keeps previous date Isha after midnight',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.utc(2025, 6, 22, 0, 10);
    final viewModel = PrayerViewModel(
      _FixedLocation(LocationData(
        latitude: 64.1466,
        longitude: -21.9426,
        city: 'Reykjavik',
        zoneId: 'Atlantic/Reykjavik',
        countryCode: 'IS',
        isManual: true,
      )),
      _NoopNotifications(),
      now: () => now,
    );
    for (var i = 0; i < 20 && viewModel.prayerTimes == null; i++) {
      await tester.pump();
    }
    final previous = prayerTimesForDate(
      const PrayerCoordinates(64.1466, -21.9426),
      DateTime.utc(2025, 6, 21),
      zoneId: 'Atlantic/Reykjavik',
    );
    expect(previous.isha.isAfter(now), isTrue);
    expect(viewModel.prayerTimes!.date, DateTime.utc(2025, 6, 22));
    expect(viewModel.nextPrayer, PrayerEvent.isha);
    expect(viewModel.nextPrayerName, contains('من أمس'));
    expect(viewModel.isNextEventOnDisplayedDate(PrayerEvent.isha), isFalse);
    expect(viewModel.timeUntilNextPrayer, previous.isha.difference(now));
    await tester.pump(const Duration(milliseconds: 1));
    viewModel.dispose();
  });

  test('notification window retains valid events before the first polar day',
      () {
    const coordinates = PrayerCoordinates(67.8558, 20.2253);
    final valid = prayerTimesForDate(coordinates, DateTime.utc(2025, 5, 20),
        zoneId: 'Europe/Stockholm');
    expect(valid.sunrise.isBefore(valid.maghrib), isTrue);
    final scheduled = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: tz.TZDateTime(tz.getLocation('Europe/Stockholm'), 2025, 5, 20),
      voice: 'mishary.mp3',
      preFajrReminder: false,
      zoneId: 'Europe/Stockholm',
    );
    expect(scheduled, isNotEmpty);
    expect(scheduled.any((item) => item.when == valid.dhuhr), isTrue);
    final transition = prayerDayResultForDate(
        coordinates, DateTime.utc(2025, 5, 27),
        zoneId: 'Europe/Stockholm');
    expect(transition.forEvent(PrayerEvent.sunrise).isAvailable, isTrue);
    expect(transition.forEvent(PrayerEvent.maghrib).isAvailable, isTrue);
    expect(transition.forEvent(PrayerEvent.dhuhr).isAvailable, isTrue);
    expect(transition.isComplete, isFalse);
    expect(
        scheduled.any((item) =>
            item.eventIds.any((id) => id.startsWith('2025-05-27|dhuhr|'))),
        isTrue);
  });

  testWidgets('next polar day does not hide otherwise valid current day',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const coordinates = PrayerCoordinates(67.8558, 20.2253);
    final valid = prayerTimesForDate(coordinates, DateTime.utc(2025, 5, 26),
        zoneId: 'Europe/Stockholm');
    expect(valid.sunrise.isBefore(valid.maghrib), isTrue);
    final viewModel = PrayerViewModel(
      _FixedLocation(LocationData(
        latitude: coordinates.latitude,
        longitude: coordinates.longitude,
        city: 'Kiruna',
        zoneId: 'Europe/Stockholm',
        countryCode: 'SE',
        isManual: true,
      )),
      _NoopNotifications(),
      now: () => DateTime.utc(2025, 5, 26, 10),
    );
    for (var i = 0; i < 20 && viewModel.isLoading; i++) {
      await tester.pump();
    }
    expect(viewModel.prayerTimes, isNotNull);
    expect(viewModel.prayerTimes!.dhuhr, valid.dhuhr);
    expect(viewModel.errorMessage, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    viewModel.dispose();
  });

  test('middle-of-night policy can coincide with next Fajr without shifting',
      () {
    const coordinates = PrayerCoordinates(52.52, 13.405);
    const preferences = PrayerCalculationPreferences(
        latitudeRuleOverride: LatitudeRule.middleOfNight);
    final today = prayerTimesForDate(coordinates, DateTime.utc(2025, 6, 21),
        zoneId: 'Europe/Berlin', preferences: preferences);
    final tomorrow = prayerTimesForDate(coordinates, DateTime.utc(2025, 6, 22),
        zoneId: 'Europe/Berlin', preferences: preferences);
    expect(today.isha, tomorrow.fajr);
    final scheduled = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: tz.TZDateTime(tz.getLocation('Europe/Berlin'), 2025, 6, 21),
      voice: 'mishary.mp3',
      preFajrReminder: false,
      preferences: preferences,
      zoneId: 'Europe/Berlin',
    );
    expect(scheduled.where((n) => n.when == today.isha), hasLength(1));
    final simultaneous = scheduled.singleWhere((n) => n.when == today.isha);
    expect(simultaneous.eventIds, hasLength(2));
    expect(simultaneous.title, contains('العشاء والفجر'));
    expect(scheduled.any((n) => n.when == tomorrow.dhuhr), isTrue);
    final repeated = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: tz.TZDateTime(tz.getLocation('Europe/Berlin'), 2025, 6, 21),
      voice: 'mishary.mp3',
      preFajrReminder: false,
      preferences: preferences,
      zoneId: 'Europe/Berlin',
    );
    expect(
        repeated.singleWhere((n) => n.when == today.isha).id, simultaneous.id);
  });
}
