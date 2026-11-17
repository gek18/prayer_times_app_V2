import 'package:adhan/adhan.dart' as adhan;
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:prayer_times_app/data/services/umm_al_qura_ramadan.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
  const makkah = PrayerCoordinates(21.4225, 39.8262, countryCode: 'SA');

  final confirmed = <(DateTime, DateTime)>[
    (DateTime.utc(2023, 3, 23), DateTime.utc(2023, 4, 21)),
    (DateTime.utc(2024, 3, 11), DateTime.utc(2024, 4, 10)),
    (DateTime.utc(2025, 3, 1), DateTime.utc(2025, 3, 30)),
    (DateTime.utc(2026, 2, 18), DateTime.utc(2026, 3, 20)),
  ];

  test('confirmed Saudi boundaries cover both sides across four years', () {
    for (final (start, end) in confirmed) {
      for (final (date, expected) in [
        (start.subtract(const Duration(days: 2)), false),
        (start.subtract(const Duration(days: 1)), false),
        (start, true),
        (start.add(const Duration(days: 1)), true),
        (end.subtract(const Duration(days: 2)), true),
        (end.subtract(const Duration(days: 1)), true),
        (end, false),
        (end.add(const Duration(days: 1)), false),
      ]) {
        expect(isUmmAlQuraRamadanDate(date), expected, reason: '$date');
        final day = prayerTimesForDate(makkah, date, zoneId: 'Asia/Riyadh');
        expect(day.isha.difference(day.maghrib),
            Duration(minutes: expected ? 120 : 90),
            reason: '$date');
      }
    }
  });

  test('only Umm al-Qura Isha changes; solar times and offsets stay exact', () {
    final date = DateTime.utc(2025, 3, 10);
    final raw = adhan.PrayerTimes(
      adhan.Coordinates(makkah.latitude, makkah.longitude),
      adhan.DateComponents(date.year, date.month, date.day),
      adhan.CalculationMethod.umm_al_qura.getParameters(),
    );
    final ramadan = prayerTimesForDate(makkah, date, zoneId: 'Asia/Riyadh');
    expect(ramadan.fajr, raw.fajr.toUtc());
    expect(ramadan.maghrib, raw.maghrib.toUtc());
    expect(
        ramadan.isha.difference(raw.isha.toUtc()), const Duration(minutes: 30));

    const preferences = PrayerCalculationPreferences(
      minuteOffsets: {PrayerEvent.fajr: -2, PrayerEvent.isha: 3},
    );
    final offset = prayerTimesForDate(makkah, date,
        zoneId: 'Asia/Riyadh', preferences: preferences);
    expect(offset.fajr.difference(ramadan.fajr), const Duration(minutes: -2));
    expect(offset.maghrib, ramadan.maghrib);
    expect(offset.isha.difference(ramadan.isha), const Duration(minutes: 3));

    final other = prayerTimesForDate(makkah, date,
        zoneId: 'Asia/Riyadh',
        preferences: const PrayerCalculationPreferences(
            methodOverride: PrayerMethod.muslimWorldLeague));
    final otherRaw = adhan.PrayerTimes(
      adhan.Coordinates(makkah.latitude, makkah.longitude),
      adhan.DateComponents(date.year, date.month, date.day),
      adhan.CalculationMethod.muslim_world_league.getParameters(),
    );
    expect(other.fajr, otherRaw.fajr.toUtc());
    expect(other.maghrib, otherRaw.maghrib.toUtc());
    expect(other.isha, otherRaw.isha.toUtc());
  });

  test('notification window uses the same times across Ramadan boundaries', () {
    for (final (start, end) in confirmed) {
      for (final date in [start, end.subtract(const Duration(days: 1)), end]) {
        final day = prayerTimesForDate(makkah, date, zoneId: 'Asia/Riyadh');
        final localMidnight = tz.TZDateTime(
            tz.getLocation('Asia/Riyadh'), date.year, date.month, date.day);
        final scheduled = PrayerSchedule.upcoming(
          coordinates: makkah,
          now: localMidnight,
          voice: 'mishary.mp3',
          preFajrReminder: true,
          zoneId: 'Asia/Riyadh',
        );
        for (final event in [
          PrayerEvent.fajr,
          PrayerEvent.maghrib,
          PrayerEvent.isha,
        ]) {
          expect(scheduled.where((n) => n.when == day.timeFor(event)),
              hasLength(1),
              reason: '$date $event');
        }
      }
    }
  });
}
