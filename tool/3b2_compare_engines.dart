// ignore_for_file: file_names

import 'dart:io';

import 'package:adhan/adhan.dart' as old;
import 'package:adhan_dart/adhan_dart.dart' as newer;
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

typedef Place = ({
  String name,
  double lat,
  double lon,
  String country,
  String zone
});

const places = <Place>[
  (
    name: 'Istanbul',
    lat: 41.0082,
    lon: 28.9784,
    country: 'TR',
    zone: 'Europe/Istanbul'
  ),
  (
    name: 'Siirt',
    lat: 37.9333,
    lon: 41.95,
    country: 'TR',
    zone: 'Europe/Istanbul'
  ),
  (
    name: 'Berlin',
    lat: 52.52,
    lon: 13.405,
    country: 'DE',
    zone: 'Europe/Berlin'
  ),
  (
    name: 'London',
    lat: 51.5074,
    lon: -0.1278,
    country: 'GB',
    zone: 'Europe/London'
  ),
  (
    name: 'Stockholm',
    lat: 59.3293,
    lon: 18.0686,
    country: 'SE',
    zone: 'Europe/Stockholm'
  ),
  (
    name: 'Makkah',
    lat: 21.4225,
    lon: 39.8262,
    country: 'SA',
    zone: 'Asia/Riyadh'
  ),
  (
    name: 'Glenfinnan',
    lat: 56.87,
    lon: -5.45,
    country: 'GB',
    zone: 'Europe/London'
  ),
  (
    name: 'Detroit',
    lat: 42.3314,
    lon: -83.0458,
    country: 'US',
    zone: 'America/Detroit'
  ),
  (
    name: 'Buenos Aires',
    lat: -34.6037,
    lon: -58.3816,
    country: 'AR',
    zone: 'America/Argentina/Buenos_Aires'
  ),
  (
    name: 'Sydney',
    lat: -33.8688,
    lon: 151.2093,
    country: 'AU',
    zone: 'Australia/Sydney'
  ),
  (
    name: 'Quito',
    lat: -0.1807,
    lon: -78.4678,
    country: 'EC',
    zone: 'America/Guayaquil'
  ),
  (
    name: 'Kiruna',
    lat: 67.8558,
    lon: 20.2253,
    country: 'SE',
    zone: 'Europe/Stockholm'
  ),
];

const dates = <String>[
  '2025-03-01',
  '2025-03-10',
  '2025-03-20',
  '2025-03-29',
  '2025-03-30',
  '2025-06-21',
  '2025-09-22',
  '2025-10-25',
  '2025-10-26',
  '2025-12-21',
  '2025-11-01',
  '2025-11-02',
  '2025-04-05',
  '2025-04-06',
  '2025-10-04',
  '2025-10-05',
];

newer.CalculationParameters matchingParameters(PrayerCalculationProfile p) {
  final params = switch (p.method) {
    PrayerMethod.turkey => newer.CalculationMethodParameters.turkiye(),
    PrayerMethod.muslimWorldLeague =>
      newer.CalculationMethodParameters.muslimWorldLeague(),
    PrayerMethod.ummAlQura => newer.CalculationMethodParameters.ummAlQura(),
    PrayerMethod.egyptian => newer.CalculationMethodParameters.egyptian(),
    PrayerMethod.karachi => newer.CalculationMethodParameters.karachi(),
  };
  params.madhab = p.asrSchool == AsrSchool.hanafi
      ? newer.Madhab.hanafi
      : newer.Madhab.shafi;
  params.highLatitudeRule = switch (p.latitudeRule) {
    LatitudeRule.middleOfNight => newer.HighLatitudeRule.middleOfTheNight,
    LatitudeRule.seventhOfNight => newer.HighLatitudeRule.seventhOfTheNight,
    LatitudeRule.twilightAngle => newer.HighLatitudeRule.twilightAngle,
  };
  for (final entry in p.minuteOffsets.entries) {
    params.adjustments[switch (entry.key) {
      PrayerEvent.fajr => newer.Prayer.fajr,
      PrayerEvent.sunrise => newer.Prayer.sunrise,
      PrayerEvent.dhuhr => newer.Prayer.dhuhr,
      PrayerEvent.asr => newer.Prayer.asr,
      PrayerEvent.maghrib => newer.Prayer.maghrib,
      PrayerEvent.isha => newer.Prayer.isha,
    }] = entry.value;
  }
  return params;
}

DateTime newTime(newer.PrayerTimes p, PrayerEvent event) => switch (event) {
      PrayerEvent.fajr => p.fajr,
      PrayerEvent.sunrise => p.sunrise,
      PrayerEvent.dhuhr => p.dhuhr,
      PrayerEvent.asr => p.asr,
      PrayerEvent.maghrib => p.maghrib,
      PrayerEvent.isha => p.isha,
    };

String localClock(DateTime instant, tz.Location zone) {
  final t = tz.TZDateTime.from(instant, zone);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
  final rows = <String>[
    'place,date,method,prayer,old_local,new_local,new_precise_local,delta_seconds,precision_delta_seconds,old_utc,new_utc,status'
  ];
  final summaries = <String>[
    'place,date,fajr_s,sunrise_s,dhuhr_s,asr_s,maghrib_s,isha_s'
  ];
  var comparisons = 0;
  var overMinute = 0;
  var largestDelta = 0;
  for (final place in places) {
    final coords =
        PrayerCoordinates(place.lat, place.lon, countryCode: place.country);
    final zone = tz.getLocation(place.zone);
    final profile = const PrayerCalculationPreferences().resolve(coords);
    for (final dateText in dates) {
      final date = DateTime.parse(dateText);
      PrayerDay? current;
      newer.PrayerTimes? alternative;
      newer.PrayerTimes? precise;
      String status = 'ok';
      try {
        current = prayerTimesForDate(coords, date, zoneId: place.zone);
      } catch (e) {
        status = 'old_${e.runtimeType}';
      }
      try {
        final parameters = matchingParameters(profile);
        alternative = newer.PrayerTimes(
            date: date,
            coordinates: newer.Coordinates(place.lat, place.lon),
            calculationParameters: parameters);
        precise = newer.PrayerTimes(
            date: date,
            coordinates: newer.Coordinates(place.lat, place.lon),
            calculationParameters: matchingParameters(profile),
            precision: true);
      } catch (e) {
        status = '${status}_new_${e.runtimeType}';
      }
      final deltas = <String>[];
      for (final event in PrayerEvent.values) {
        if (current == null || alternative == null || precise == null) {
          rows.add(
              '${place.name},$dateText,${profile.method.name},${event.name},,,,,,,,$status');
          deltas.add('NA');
          continue;
        }
        final a = current.timeFor(event);
        final b = newTime(alternative, event).toUtc();
        final c = newTime(precise, event).toUtc();
        final delta = b.difference(a).inSeconds;
        final precisionDelta = c.difference(b).inSeconds;
        comparisons++;
        if (delta.abs() > 60) overMinute++;
        if (delta.abs() > largestDelta) largestDelta = delta.abs();
        rows.add('${place.name},$dateText,${profile.method.name},${event.name},'
            '${localClock(a, zone)},${localClock(b, zone)},${localClock(c, zone)},'
            '$delta,$precisionDelta,${a.toIso8601String()},${b.toIso8601String()},ok');
        deltas.add('$delta');
      }
      summaries.add('${place.name},$dateText,${deltas.join(',')}');
    }
  }
  Directory('docs').createSync(recursive: true);
  File('docs/3b2_engine_comparison.csv')
      .writeAsStringSync('${rows.join('\n')}\n');
  File('docs/3b2_engine_delta_summary.csv')
      .writeAsStringSync('${summaries.join('\n')}\n');
  stdout.writeln(
      'comparisons=$comparisons over_60s=$overMinute max_delta_s=$largestDelta');

  const iterations = 5000;
  final oldParameters =
      old.CalculationMethod.muslim_world_league.getParameters();
  final newParameters = newer.CalculationMethodParameters.muslimWorldLeague();
  final oldCoords = old.Coordinates(52.52, 13.405);
  const newCoords = newer.Coordinates(52.52, 13.405);
  final oldDate = old.DateComponents(2025, 3, 20);
  final newDate = DateTime.utc(2025, 3, 20);
  void oldBatch() {
    for (var i = 0; i < iterations; i++) {
      old.PrayerTimes(oldCoords, oldDate, oldParameters);
    }
  }

  void newBatch() {
    for (var i = 0; i < iterations; i++) {
      newer.PrayerTimes(
          date: newDate,
          coordinates: newCoords,
          calculationParameters: newParameters);
    }
  }

  int measure(void Function() batch) {
    final watch = Stopwatch()..start();
    batch();
    return watch.elapsedMicroseconds;
  }

  oldBatch();
  newBatch();
  final oldRuns = <int>[];
  final newRuns = <int>[];
  for (var round = 0; round < 7; round++) {
    if (round.isEven) {
      oldRuns.add(measure(oldBatch));
      newRuns.add(measure(newBatch));
    } else {
      newRuns.add(measure(newBatch));
      oldRuns.add(measure(oldBatch));
    }
  }
  oldRuns.sort();
  newRuns.sort();
  stdout.writeln(
      'benchmark_iterations=$iterations old_median_us=${oldRuns[3]} new_median_us=${newRuns[3]} old_runs=$oldRuns new_runs=$newRuns rss_after=${ProcessInfo.currentRss}');
}
