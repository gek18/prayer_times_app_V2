import 'package:adhan/adhan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class _ReferenceCase {
  const _ReferenceCase(this.city, this.zone, this.latitude, this.longitude,
      this.date, this.reference);

  final String city;
  final String zone;
  final double latitude;
  final double longitude;
  final String date;
  final List<String> reference;
}

// Independent AlAdhan API, method=13, school=0, latitudeAdjustmentMethod=1.
// Example source: https://api.aladhan.com/v1/timings/21-06-2025?latitude=41.0082&longitude=28.9784&method=13&school=0&latitudeAdjustmentMethod=1
const _cases = <_ReferenceCase>[
  _ReferenceCase('Istanbul', 'Europe/Istanbul', 41.0082, 28.9784, '2025-06-21',
      ['03:24', '05:25', '13:11', '17:11', '20:47', '22:38']),
  _ReferenceCase('Istanbul', 'Europe/Istanbul', 41.0082, 28.9784, '2025-12-21',
      ['06:46', '08:19', '13:07', '15:25', '17:46', '19:13']),
  _ReferenceCase('Siirt', 'Europe/Istanbul', 37.9333, 41.95, '2025-06-21',
      ['02:54', '04:43', '12:19', '16:12', '19:45', '21:26']),
  _ReferenceCase('Siirt', 'Europe/Istanbul', 37.9333, 41.95, '2025-12-21',
      ['05:50', '07:17', '12:15', '14:43', '17:03', '18:26']),
  _ReferenceCase('Berlin', 'Europe/Berlin', 52.52, 13.405, '2025-06-21',
      ['01:08', '04:36', '13:13', '17:37', '21:40', '01:08']),
  _ReferenceCase('Berlin', 'Europe/Berlin', 52.52, 13.405, '2025-12-21',
      ['06:07', '08:08', '12:10', '13:43', '16:01', '17:55']),
  _ReferenceCase('London', 'Europe/London', 51.5074, -0.1278, '2025-06-21',
      ['01:02', '04:36', '13:07', '17:29', '21:29', '01:02']),
  _ReferenceCase('London', 'Europe/London', 51.5074, -0.1278, '2025-12-21',
      ['05:59', '07:57', '12:04', '13:42', '16:01', '17:51']),
  _ReferenceCase('Stockholm', 'Europe/Stockholm', 59.3293, 18.0686,
      '2025-06-21', ['00:50', '03:24', '12:55', '17:34', '22:15', '00:50']),
  _ReferenceCase('Stockholm', 'Europe/Stockholm', 59.3293, 18.0686,
      '2025-12-21', ['06:02', '08:36', '11:51', '12:46', '14:55', '17:22']),
  _ReferenceCase('Makkah', 'Asia/Riyadh', 21.4225, 39.8262, '2025-06-21',
      ['04:14', '05:32', '12:28', '15:46', '19:13', '20:26']),
  _ReferenceCase('Makkah', 'Asia/Riyadh', 21.4225, 39.8262, '2025-12-21',
      ['05:34', '06:47', '12:24', '15:27', '17:51', '18:59']),
  // The following independent rows straddle the European DST changes.
  _ReferenceCase('Berlin', 'Europe/Berlin', 52.52, 13.405, '2025-03-29',
      ['03:47', '05:40', '12:16', '15:42', '18:43', '20:29']),
  _ReferenceCase('Berlin', 'Europe/Berlin', 52.52, 13.405, '2025-03-30',
      ['04:44', '06:38', '13:16', '16:43', '19:44', '21:31']),
  _ReferenceCase('Berlin', 'Europe/Berlin', 52.52, 13.405, '2025-10-25',
      ['05:55', '07:43', '12:55', '15:25', '17:57', '19:38']),
  _ReferenceCase('Berlin', 'Europe/Berlin', 52.52, 13.405, '2025-10-26',
      ['04:57', '06:45', '11:55', '14:24', '16:55', '18:36']),
  _ReferenceCase('London', 'Europe/London', 51.5074, -0.1278, '2025-03-29',
      ['03:45', '05:35', '12:10', '15:37', '18:36', '20:19']),
  _ReferenceCase('London', 'Europe/London', 51.5074, -0.1278, '2025-03-30',
      ['04:42', '06:33', '13:10', '16:38', '19:38', '21:21']),
  _ReferenceCase('London', 'Europe/London', 51.5074, -0.1278, '2025-10-25',
      ['05:50', '07:35', '12:50', '15:22', '17:53', '19:32']),
  _ReferenceCase('London', 'Europe/London', 51.5074, -0.1278, '2025-10-26',
      ['04:51', '06:37', '11:49', '14:20', '16:51', '18:30']),
  _ReferenceCase('Stockholm', 'Europe/Stockholm', 59.3293, 18.0686,
      '2025-03-29', ['02:52', '05:15', '11:57', '15:18', '18:31', '20:44']),
  _ReferenceCase('Stockholm', 'Europe/Stockholm', 59.3293, 18.0686,
      '2025-03-30', ['03:48', '06:12', '12:57', '16:19', '19:33', '21:48']),
  _ReferenceCase('Stockholm', 'Europe/Stockholm', 59.3293, 18.0686,
      '2025-10-25', ['05:32', '07:43', '12:37', '14:45', '17:19', '19:22']),
  _ReferenceCase('Stockholm', 'Europe/Stockholm', 59.3293, 18.0686,
      '2025-10-26', ['04:35', '06:45', '11:37', '13:43', '16:17', '18:20']),
  _ReferenceCase('Istanbul', 'Europe/Istanbul', 41.0082, 28.9784, '2025-03-29',
      ['05:19', '06:45', '13:14', '16:44', '19:33', '20:54']),
  _ReferenceCase('Istanbul', 'Europe/Istanbul', 41.0082, 28.9784, '2025-03-30',
      ['05:17', '06:44', '13:14', '16:45', '19:34', '20:55']),
  _ReferenceCase('Istanbul', 'Europe/Istanbul', 41.0082, 28.9784, '2025-10-25',
      ['05:55', '07:20', '12:53', '15:48', '18:16', '19:36']),
  _ReferenceCase('Istanbul', 'Europe/Istanbul', 41.0082, 28.9784, '2025-10-26',
      ['05:56', '07:21', '12:53', '15:47', '18:14', '19:35']),
];

String _hhmm(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

int _minute(String value) =>
    int.parse(value.substring(0, 2)) * 60 + int.parse(value.substring(3, 5));

void main() {
  tzdata.initializeTimeZones();
  const turkey = PrayerCalculationPreferences(
    methodOverride: PrayerMethod.turkey,
    latitudeRuleOverride: LatitudeRule.middleOfNight,
  );
  for (final sample in _cases) {
    test('${sample.city} ${sample.date} compared with independent table', () {
      final date = DateTime.parse(sample.date);
      final times = prayerTimesForDate(
          PrayerCoordinates(sample.latitude, sample.longitude), date,
          preferences: turkey, zoneId: sample.zone);
      final zone = tz.getLocation(sample.zone);
      final actual = [
        times.fajr,
        times.sunrise,
        times.dhuhr,
        times.asr,
        times.maghrib,
        times.isha,
      ].map((value) => tz.TZDateTime.from(value, zone)).toList();
      final actualText = actual.map(_hhmm).toList();
      for (var i = 0; i < actualText.length; i++) {
        final delta = _minute(actualText[i]) - _minute(sample.reference[i]);
        expect(delta.abs(), lessThanOrEqualTo(6),
            reason: '${sample.city} ${sample.date} prayer $i');
      }
      for (var i = 1; i < actual.length; i++) {
        expect(actual[i].isAfter(actual[i - 1]), isTrue);
      }
    });
  }

  test('automatic high-latitude rule separates Isha and next-day Fajr', () {
    for (final sample in _cases.where((item) =>
        item.date == '2025-06-21' &&
        const {'Berlin', 'London', 'Stockholm'}.contains(item.city))) {
      final coordinates = PrayerCoordinates(sample.latitude, sample.longitude);
      final today = prayerTimesForDate(coordinates, DateTime(2025, 6, 21));
      final tomorrow = prayerTimesForDate(coordinates, DateTime(2025, 6, 22));
      final gap = tomorrow.fajr.difference(today.isha).inMinutes.abs();
      expect(gap, greaterThan(2), reason: sample.city);
      final schedule = PrayerSchedule.upcoming(
        coordinates: coordinates,
        now: DateTime(2025, 6, 20),
        voice: 'mishary.mp3',
        preFajrReminder: false,
      );
      expect(schedule.where((item) => item.when == today.isha), hasLength(1),
          reason: sample.city);
    }
  });

  test('polar-day calculation currently throws at Kiruna', () {
    expect(
      () => prayerTimesForDate(
          PrayerCoordinates(67.8558, 20.2253), DateTime(2025, 6, 21)),
      throwsA(isA<PrayerCalculationFailure>()),
    );
  });

  test('polar-night calculation behavior at Kiruna', () {
    expect(
      () => prayerTimesForDate(
          PrayerCoordinates(67.8558, 20.2253), DateTime(2025, 12, 21)),
      throwsA(isA<PrayerCalculationFailure>()),
    );
  });

  test('Asr school changes the result without changing other prayers', () {
    for (final sample in _cases.where((item) => item.date == '2025-06-21')) {
      final coordinates = PrayerCoordinates(sample.latitude, sample.longitude);
      final date = DateComponents(2025, 6, 21);
      final shafi = prayerTimesForDate(coordinates, DateTime(2025, 6, 21),
          preferences: turkey);
      final params = CalculationMethod.turkey.getParameters()
        ..madhab = Madhab.hanafi
        ..highLatitudeRule = HighLatitudeRule.middle_of_the_night
        ..adjustments = PrayerAdjustments();
      final hanafi = PrayerTimes(
          Coordinates(sample.latitude, sample.longitude), date, params);
      final difference = hanafi.asr.toUtc().difference(shafi.asr).inMinutes;
      expect(difference, greaterThan(0));
      expect(hanafi.fajr.toUtc(), shafi.fajr);
      expect(hanafi.dhuhr.toUtc(), shafi.dhuhr);
      expect(hanafi.maghrib.toUtc(), shafi.maghrib);
    }
  });

  test('winter notifications use the same instants as displayed prayers', () {
    for (final sample in _cases.where((item) => item.date == '2025-12-21')) {
      final location = tz.getLocation(sample.zone);
      final now = tz.TZDateTime(location, 2025, 12, 20, 23, 59);
      final visible = prayerTimesForDate(
          PrayerCoordinates(sample.latitude, sample.longitude),
          DateTime(2025, 12, 21),
          preferences: turkey,
          zoneId: sample.zone);
      final schedule = PrayerSchedule.upcoming(
        coordinates: PrayerCoordinates(sample.latitude, sample.longitude),
        now: now,
        voice: 'mishary.mp3',
        preFajrReminder: false,
        preferences: turkey,
        zoneId: sample.zone,
      );
      final visiblePrayerTimes = [
        visible.fajr,
        visible.dhuhr,
        visible.asr,
        visible.maghrib,
        visible.isha,
      ];
      for (final when in visiblePrayerTimes) {
        expect(schedule.where((item) => item.when == when), hasLength(1),
            reason: '${sample.city}: $when');
      }
      expect(schedule.any((item) => item.when == visible.sunrise), isFalse);
    }
  });

  test('midnight schedules the next date across both DST transitions', () {
    for (final sample in _cases.where((item) =>
        (item.city == 'Berlin' || item.city == 'Istanbul') &&
        (item.date == '2025-03-30' || item.date == '2025-10-26'))) {
      final zone = tz.getLocation(sample.zone);
      final date = DateTime.parse(sample.date);
      final beforeMidnight =
          tz.TZDateTime(zone, date.year, date.month, date.day - 1, 23, 59);
      final schedule = PrayerSchedule.upcoming(
        coordinates: PrayerCoordinates(sample.latitude, sample.longitude),
        now: beforeMidnight,
        voice: 'mishary.mp3',
        preFajrReminder: false,
        preferences: turkey,
        zoneId: sample.zone,
      );
      final first = tz.TZDateTime.from(schedule.first.when, zone);
      expect(schedule.first.title, 'حان الآن موعد الفجر');
      expect(first.year, date.year);
      expect(first.month, date.month);
      expect(first.day, date.day);
      expect((_minute(_hhmm(first)) - _minute(sample.reference[0])).abs(),
          lessThanOrEqualTo(1));
    }
  });
}
