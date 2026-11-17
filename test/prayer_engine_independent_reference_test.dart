import 'dart:io';

import 'package:adhan_dart/adhan_dart.dart' as newer;
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../tool/3b2_compare_engines.dart' as audit;

List<Map<String, String>> rows(String path) {
  final lines = File(path).readAsLinesSync();
  final headers = lines.first.replaceAll('"', '').split(',');
  return [
    for (final line in lines.skip(1))
      Map.fromIterables(headers, line.replaceAll('"', '').split(',')),
  ];
}

int minute(String text) {
  final parts = text.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

int localMinute(DateTime instant, tz.Location zone) {
  final value = tz.TZDateTime.from(instant, zone);
  return value.hour * 60 + value.minute;
}

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));

  test('both engines agree with independent USNO solar events', () {
    var count = 0;
    for (final row in rows('docs/3b2_usno_solar_reference.csv')) {
      if (row['status'] != 'ok' || row['sunrise']!.isEmpty) continue;
      final place = audit.places.singleWhere((p) => p.name == row['place']);
      final zone = tz.getLocation(place.zone);
      final date = DateTime.parse(row['date']!);
      final coords =
          PrayerCoordinates(place.lat, place.lon, countryCode: place.country);
      final current = prayerTimesForDate(coords, date, zoneId: place.zone);
      final parameters = audit.matchingParameters(current.profile);
      final candidate = newer.PrayerTimes(
        date: date,
        coordinates: newer.Coordinates(place.lat, place.lon),
        calculationParameters: parameters,
      );
      final sunriseOffset =
          current.profile.method == PrayerMethod.turkey ? -7 : 0;
      final transitOffset = switch (current.profile.method) {
        PrayerMethod.turkey => 5,
        PrayerMethod.ummAlQura => 0,
        _ => 1,
      };
      final sunsetOffset =
          current.profile.method == PrayerMethod.turkey ? 7 : 0;
      for (final events in [
        (current.sunrise, candidate.sunrise, row['sunrise']!, sunriseOffset),
        (current.dhuhr, candidate.dhuhr, row['transit']!, transitOffset),
        (current.maghrib, candidate.maghrib, row['sunset']!, sunsetOffset),
      ]) {
        final (oldTime, newTime, reference, adjustment) = events;
        final expected = minute(reference);
        expect((localMinute(oldTime, zone) - adjustment - expected).abs(),
            lessThanOrEqualTo(1),
            reason: '${place.name} ${row['date']}');
        expect((localMinute(newTime, zone) - adjustment - expected).abs(),
            lessThanOrEqualTo(1),
            reason: '${place.name} ${row['date']}');
        count++;
      }
    }
    expect(count, 66);
  });

  test('Ramadan religious-method reference isolates the Isha interval', () {
    const coords = PrayerCoordinates(21.4225, 39.8262, countryCode: 'SA');
    final zone = tz.getLocation('Asia/Riyadh');
    for (final row in rows('docs/3b2_ramadan_reference.csv')) {
      expect(row['status'], 'ok');
      final parts = row['gregorian']!.split('-');
      final date = DateTime.utc(
          int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
      final current = prayerTimesForDate(coords, date, zoneId: zone.name);
      expect((localMinute(current.fajr, zone) - minute(row['fajr']!)).abs(),
          lessThanOrEqualTo(1));
      expect(
          (localMinute(current.maghrib, zone) - minute(row['maghrib']!)).abs(),
          lessThanOrEqualTo(1));
      final ishaGap = minute(row['isha']!) - localMinute(current.isha, zone);
      // The API continues its 120-minute interval on 1 Shawwal (30 March),
      // contrary to the Saudi Supreme Court's announced month boundary.
      expect(ishaGap, row['gregorian'] == '30-03-2025' ? 30 : 0);
    }
  });

  test('Istanbul agrees with the published Diyanet daily table', () {
    // https://namazvakitleri.diyanet.gov.tr/tr-TR/9541/istanbul-icin-namaz-vakti
    final date = DateTime.utc(2026, 6, 21);
    final day = prayerTimesForDate(
      const PrayerCoordinates(41.0082, 28.9784, countryCode: 'TR'),
      date,
      zoneId: 'Europe/Istanbul',
    );
    final zone = tz.getLocation('Europe/Istanbul');
    final official = ['03:24', '05:25', '13:11', '17:11', '20:47', '22:38'];
    for (var i = 0; i < PrayerEvent.values.length; i++) {
      final actual = localMinute(day.timeFor(PrayerEvent.values[i]), zone);
      expect((actual - minute(official[i])).abs(), lessThanOrEqualTo(1),
          reason: PrayerEvent.values[i].name);
    }
  });

  test('candidate polar policies still produce invalid Kiruna events', () {
    final date = DateTime.utc(2025, 6, 21);
    const coordinates = PrayerCoordinates(67.8558, 20.2253, countryCode: 'SE');
    expect(
      () => prayerTimesForDate(coordinates, date, zoneId: 'Europe/Stockholm'),
      throwsA(isA<PrayerCalculationFailure>()),
    );
    for (final policy in newer.PolarCircleResolution.values) {
      final parameters = newer.CalculationMethodParameters.muslimWorldLeague()
        ..highLatitudeRule = newer.HighLatitudeRule.seventhOfTheNight
        ..polarCircleResolution = policy;
      final day = newer.PrayerTimes(
        date: date,
        coordinates: newer.Coordinates(67.8558, 20.2253),
        calculationParameters: parameters,
      );
      expect(day.sunrise.month, isNot(6), reason: policy.name);
      expect(day.maghrib.isBefore(day.isha), isFalse, reason: policy.name);
    }
  });
}
