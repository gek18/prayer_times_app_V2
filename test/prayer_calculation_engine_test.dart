import 'package:adhan/adhan.dart' as adhan;
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_location_zone.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));

  test('regional defaults are explicit and can be overridden', () {
    const settings = PrayerCalculationPreferences();
    expect(
        settings
            .resolve(const PrayerCoordinates(41, 29, countryCode: 'TR'))
            .method,
        PrayerMethod.turkey);
    expect(
        settings
            .resolve(const PrayerCoordinates(21, 40, countryCode: 'SA'))
            .method,
        PrayerMethod.ummAlQura);
    expect(
        settings
            .resolve(const PrayerCoordinates(52, 13, countryCode: 'DE'))
            .method,
        PrayerMethod.muslimWorldLeague);
    expect(
        settings
            .resolve(const PrayerCoordinates(52, 13, countryCode: 'DE'))
            .latitudeRule,
        LatitudeRule.seventhOfNight);
    expect(
        settings
            .resolve(const PrayerCoordinates(-34, 151, countryCode: 'AU'))
            .latitudeRule,
        LatitudeRule.middleOfNight);
    const manual = PrayerCalculationPreferences(
      methodOverride: PrayerMethod.karachi,
      asrSchool: AsrSchool.hanafi,
      latitudeRuleOverride: LatitudeRule.twilightAngle,
    );
    final resolved =
        manual.resolve(const PrayerCoordinates(52, 13, countryCode: 'DE'));
    expect(resolved.method, PrayerMethod.karachi);
    expect(resolved.asrSchool, AsrSchool.hanafi);
    expect(resolved.latitudeRule, LatitudeRule.twilightAngle);
    expect(resolved.isAutomaticMethod, isFalse);
  });

  test('Dhuhr retains only the method adjustment', () {
    const coordinates = PrayerCoordinates(41.0082, 28.9784, countryCode: 'TR');
    final day = prayerTimesForDate(coordinates, DateTime(2025, 6, 21));
    final params = adhan.CalculationMethod.turkey.getParameters()
      ..madhab = adhan.Madhab.shafi
      ..highLatitudeRule = adhan.HighLatitudeRule.middle_of_the_night;
    final direct = adhan.PrayerTimes(
      adhan.Coordinates(41.0082, 28.9784),
      adhan.DateComponents(2025, 6, 21),
      params,
    );
    expect(day.dhuhr, direct.dhuhr.toUtc());
  });

  test('manual offset is applied once in display and notifications', () {
    const coordinates = PrayerCoordinates(41.0082, 28.9784, countryCode: 'TR');
    const preferences = PrayerCalculationPreferences(
      minuteOffsets: {PrayerEvent.dhuhr: 3},
    );
    final baseline = prayerTimesForDate(coordinates, DateTime(2025, 6, 21));
    final adjusted = prayerTimesForDate(coordinates, DateTime(2025, 6, 21),
        preferences: preferences);
    expect(
        adjusted.dhuhr.difference(baseline.dhuhr), const Duration(minutes: 3));
    final schedule = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: DateTime.utc(2025, 6, 20, 20),
      voice: 'mishary.mp3',
      preFajrReminder: false,
      preferences: preferences,
      zoneId: 'Europe/Istanbul',
    );
    expect(schedule.where((item) => item.when == adjusted.dhuhr), hasLength(1));
  });

  test('high-latitude twilight is marked as estimated', () {
    const berlin = PrayerCoordinates(52.52, 13.405, countryCode: 'DE');
    final summer = prayerTimesForDate(berlin, DateTime(2025, 6, 21));
    final winter = prayerTimesForDate(berlin, DateTime(2025, 12, 21));
    expect(summer.isEstimated(PrayerEvent.fajr), isTrue);
    expect(summer.isEstimated(PrayerEvent.isha), isTrue);
    expect(winter.isEstimated(PrayerEvent.fajr), isFalse);
    expect(winter.isEstimated(PrayerEvent.isha), isFalse);
  });

  test('coordinate zones use their own DST rather than the device zone', () {
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    final berlin = PrayerLocationZone.fromVerifiedId(
      PrayerLocationZone.forCoordinates(52.52, 13.405),
    );
    final london = PrayerLocationZone.fromVerifiedId(
      PrayerLocationZone.forCoordinates(51.5074, -0.1278),
    );
    expect(berlin.name, 'Europe/Berlin');
    expect(london.name, 'Europe/London');
    expect(tz.TZDateTime(berlin, 2025, 3, 30, 12).timeZoneOffset,
        const Duration(hours: 2));
    expect(tz.TZDateTime(berlin, 2025, 12, 21, 12).timeZoneOffset,
        const Duration(hours: 1));
    expect(PrayerLocationZone.forCoordinates(-33.8688, 151.2093),
        'Australia/Sydney');
  });

  test('calculation settings round-trip through persistent preferences',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repository = PrayerCalculationSettingsRepository();
    await repository.save(const PrayerCalculationPreferences(
      methodOverride: PrayerMethod.egyptian,
      asrSchool: AsrSchool.hanafi,
      latitudeRuleOverride: LatitudeRule.seventhOfNight,
      minuteOffsets: {PrayerEvent.fajr: -2, PrayerEvent.dhuhr: 1},
    ));
    final loaded = await repository.load();
    expect(loaded.methodOverride, PrayerMethod.egyptian);
    expect(loaded.asrSchool, AsrSchool.hanafi);
    expect(loaded.latitudeRuleOverride, LatitudeRule.seventhOfNight);
    expect(loaded.minuteOffsets[PrayerEvent.fajr], -2);
    expect(loaded.minuteOffsets[PrayerEvent.dhuhr], 1);
  });

  test('invalid and polar inputs fail without manufacturing times', () {
    expect(
      () => prayerTimesForDate(
          const PrayerCoordinates(91, 0), DateTime(2025, 6, 21)),
      throwsA(isA<PrayerCalculationFailure>()),
    );
    expect(
      () => prayerTimesForDate(
          const PrayerCoordinates(67.8558, 20.2253, countryCode: 'SE'),
          DateTime(2025, 6, 21)),
      throwsA(isA<PrayerCalculationFailure>()),
    );
  });

  test('southern cities and Ramadan dates retain ordered matching requests',
      () {
    const places = [
      (
        PrayerCoordinates(-33.8688, 151.2093, countryCode: 'AU'),
        'Australia/Sydney'
      ),
      (
        PrayerCoordinates(-33.9249, 18.4241, countryCode: 'ZA'),
        'Africa/Johannesburg'
      ),
      (PrayerCoordinates(21.4225, 39.8262, countryCode: 'SA'), 'Asia/Riyadh'),
    ];
    for (final (coordinates, zoneId) in places) {
      final zone = tz.getLocation(zoneId);
      for (final day in [1, 10, 20]) {
        final date = DateTime.utc(2025, 3, day);
        final result = prayerTimesForDate(coordinates, date, zoneId: zoneId);
        final instants = PrayerEvent.values.map(result.timeFor).toList();
        for (var i = 1; i < instants.length; i++) {
          expect(instants[i].isAfter(instants[i - 1]), isTrue);
        }
        final beforeFajr = tz.TZDateTime(zone, 2025, 3, day, 0);
        final schedule = PrayerSchedule.upcoming(
          coordinates: coordinates,
          now: beforeFajr,
          voice: 'mishary.mp3',
          preFajrReminder: false,
          zoneId: zoneId,
        );
        for (final event in [
          PrayerEvent.fajr,
          PrayerEvent.dhuhr,
          PrayerEvent.asr,
          PrayerEvent.maghrib,
          PrayerEvent.isha,
        ]) {
          expect(schedule.where((item) => item.when == result.timeFor(event)),
              hasLength(1));
        }
      }
    }
  });

  test(
      'manual middle-of-night setting never schedules two audible alerts'
      ' for one instant', () {
    const coordinates = PrayerCoordinates(52.52, 13.405, countryCode: 'DE');
    final schedule = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: DateTime.utc(2025, 6, 20),
      voice: 'mishary.mp3',
      preFajrReminder: false,
      preferences: const PrayerCalculationPreferences(
        latitudeRuleOverride: LatitudeRule.middleOfNight,
      ),
      zoneId: 'Europe/Berlin',
    );
    expect(schedule.map((item) => item.when.millisecondsSinceEpoch).toSet(),
        hasLength(schedule.length));
    expect(
        schedule.any((item) =>
            item.title.contains('العشاء') && item.title.contains('الفجر')),
        isTrue);
  });
}
