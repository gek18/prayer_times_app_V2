import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_event_timeline.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../tool/3b3c_polar_audit.dart' as audit;

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));

  test('complete days preserve every old production instant exactly', () {
    for (final site in audit.sites) {
      for (final date in [
        DateTime.utc(2025, 3, 20),
        DateTime.utc(2025, 6, 21),
        DateTime.utc(2025, 9, 22),
        DateTime.utc(2025, 12, 21),
      ]) {
        final coordinates = PrayerCoordinates(site.lat, site.lon);
        PrayerDay old;
        try {
          old = prayerTimesForDate(coordinates, date, zoneId: site.zone);
        } on PrayerCalculationFailure {
          continue;
        }
        final partial =
            prayerDayResultForDate(coordinates, date, zoneId: site.zone);
        expect(partial.isComplete, isTrue, reason: '${site.name} $date');
        for (final event in PrayerEvent.values) {
          expect(partial.timeFor(event), old.timeFor(event),
              reason: '${site.name} $date ${event.name}');
        }
      }
    }
  });

  test('source separates twilight bounds, fixed intervals and user offsets',
      () {
    const berlin = PrayerCoordinates(52.52, 13.405);
    final bounded = prayerDayResultForDate(berlin, DateTime.utc(2025, 3, 20),
        zoneId: 'Europe/Berlin');
    expect(bounded.forEvent(PrayerEvent.fajr).origin,
        PrayerTimeOrigin.highLatitudeEstimate);
    expect(bounded.forEvent(PrayerEvent.fajr).astronomicalInstant, isNotNull);
    expect(bounded.forEvent(PrayerEvent.sunrise).origin,
        PrayerTimeOrigin.astronomical);
    final summer = prayerDayResultForDate(berlin, DateTime.utc(2025, 6, 21),
        zoneId: 'Europe/Berlin');
    expect(summer.forEvent(PrayerEvent.isha).origin,
        PrayerTimeOrigin.highLatitudeEstimate);
    expect(summer.forEvent(PrayerEvent.isha).astronomicalInstant, isNull);

    final makkah = prayerDayResultForDate(
      const PrayerCoordinates(21.4225, 39.8262, countryCode: 'SA'),
      DateTime.utc(2025, 3, 10),
      zoneId: 'Asia/Riyadh',
      preferences: const PrayerCalculationPreferences(
          minuteOffsets: {PrayerEvent.isha: 3}),
    );
    final fixed = makkah.forEvent(PrayerEvent.isha);
    expect(fixed.origin, PrayerTimeOrigin.fixedInterval);
    expect(fixed.astronomicalInstant, isNull);
    expect(fixed.manualOffsetMinutes, 3);
    expect(fixed.instant!.difference(makkah.timeFor(PrayerEvent.maghrib)!),
        const Duration(minutes: 123));
    final legacy = prayerTimesForDate(
      const PrayerCoordinates(21.4225, 39.8262, countryCode: 'SA'),
      DateTime.utc(2025, 3, 10),
      zoneId: 'Asia/Riyadh',
    );
    expect(legacy.isEstimated(PrayerEvent.isha), isFalse);
  });

  test('Berlin June solstice keeps the three documented policy differences',
      () {
    const coordinates = PrayerCoordinates(52.52, 13.405);
    final zone = tz.getLocation('Europe/Berlin');
    (int, int, int) localClock(DateTime instant) {
      final local = tz.TZDateTime.from(instant, zone);
      return (local.day, local.hour, local.minute);
    }

    for (final sample in [
      (LatitudeRule.middleOfNight, (21, 1, 8), (22, 1, 8)),
      (LatitudeRule.seventhOfNight, (21, 3, 42), (21, 22, 35)),
      (LatitudeRule.twilightAngle, (21, 2, 34), (21, 23, 35)),
    ]) {
      final day = prayerDayResultForDate(
        coordinates,
        DateTime.utc(2025, 6, 21),
        zoneId: zone.name,
        preferences:
            PrayerCalculationPreferences(latitudeRuleOverride: sample.$1),
      );
      expect(localClock(day.timeFor(PrayerEvent.fajr)!), sample.$2);
      expect(localClock(day.timeFor(PrayerEvent.isha)!), sample.$3);
    }
  });

  test('timeline retains one identity per event and sorts by UTC instant', () {
    const coordinates = PrayerCoordinates(64.1466, -21.9426);
    final now = DateTime.utc(2025, 6, 22, 0, 10);
    final timeline = PrayerEventTimeline.build(
      coordinates: coordinates,
      now: now,
      zoneId: 'Atlantic/Reykjavik',
      preferences: const PrayerCalculationPreferences(),
      futureDays: 2,
    );
    expect(timeline.events.map((event) => event.id).toSet(),
        hasLength(timeline.events.length));
    for (var i = 1; i < timeline.events.length; i++) {
      expect(timeline.events[i].when.isBefore(timeline.events[i - 1].when),
          isFalse);
    }
    final next = timeline.nextAfter(now)!;
    expect(next.event, PrayerEvent.isha);
    expect(next.prayerDate, DateTime.utc(2025, 6, 21));
    expect(next.when, DateTime.utc(2025, 6, 22, 0, 29));
    expect(next.zoneId, 'Atlantic/Reykjavik');
  });

  test('polar partial days retain transit without inventing sunrise', () {
    final mc = prayerDayResultForDate(
        const PrayerCoordinates(-77.8419, 166.6863), DateTime.utc(2025, 4, 20),
        zoneId: 'Antarctica/McMurdo');
    expect(mc.forEvent(PrayerEvent.dhuhr).isAvailable, isTrue);
    expect(mc.forEvent(PrayerEvent.asr).origin, PrayerTimeOrigin.unavailable);
    expect(mc.forEvent(PrayerEvent.asr).unavailableReason,
        'inconsistent_solar_geometry');
    for (final name in ['Kiruna', 'Tromso', 'Longyearbyen', 'McMurdo']) {
      final site = audit.sites.firstWhere((item) => item.name == name);
      for (final date in [
        DateTime.utc(2025, 6, 21),
        DateTime.utc(2025, 12, 21),
      ]) {
        final day = prayerDayResultForDate(
            PrayerCoordinates(site.lat, site.lon), date,
            zoneId: site.zone);
        expect(day.forEvent(PrayerEvent.sunrise).origin,
            PrayerTimeOrigin.unavailable,
            reason: '$name $date');
        expect(day.forEvent(PrayerEvent.maghrib).origin,
            PrayerTimeOrigin.unavailable,
            reason: '$name $date');
        expect(day.forEvent(PrayerEvent.dhuhr).isAvailable, isTrue,
            reason: '$name $date');
      }
    }
  });

  test('Stockholm and polar towns retain available equinox solar signs', () {
    for (final name in ['Stockholm', 'Tromso', 'Longyearbyen']) {
      final site = audit.sites.firstWhere((item) => item.name == name);
      for (final date in [
        DateTime.utc(2025, 3, 20),
        DateTime.utc(2025, 9, 22),
      ]) {
        final day = prayerDayResultForDate(
            PrayerCoordinates(site.lat, site.lon), date,
            zoneId: site.zone);
        expect(day.forEvent(PrayerEvent.sunrise).isAvailable, isTrue,
            reason: '$name $date');
        expect(day.forEvent(PrayerEvent.maghrib).isAvailable, isTrue,
            reason: '$name $date');
      }
    }
  });

  test('location date and DST boundaries keep UTC event identity', () {
    const coordinates = PrayerCoordinates(52.52, 13.405);
    for (final now in [
      DateTime.utc(2025, 3, 29, 23, 30),
      DateTime.utc(2025, 10, 25, 22, 30),
    ]) {
      final timeline = PrayerEventTimeline.build(
        coordinates: coordinates,
        now: now,
        zoneId: 'Europe/Berlin',
        preferences: const PrayerCalculationPreferences(),
        futureDays: 2,
      );
      final local = tz.TZDateTime.from(now, tz.getLocation('Europe/Berlin'));
      expect(
          timeline.days
              .containsKey(DateTime.utc(local.year, local.month, local.day)),
          isTrue);
      expect(timeline.events.map((event) => event.id).toSet(),
          hasLength(timeline.events.length));
      final scheduled = PrayerSchedule.upcoming(
        coordinates: coordinates,
        now: now,
        zoneId: 'Europe/Berlin',
        voice: 'mishary.mp3',
        preFajrReminder: false,
      );
      expect(scheduled.every((item) => item.when.isAfter(now)), isTrue);
    }
  });
}
