// ignore_for_file: avoid_print, file_names

import 'package:adhan/adhan.dart' as adhan;
import 'package:adhan/src/internal/solar_time.dart';
import 'package:adhan/src/data/time_components.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

typedef Site = ({String name, double lat, double lon, String zone});

const sites = <Site>[
  (name: 'Berlin', lat: 52.52, lon: 13.405, zone: 'Europe/Berlin'),
  (name: 'London', lat: 51.5074, lon: -0.1278, zone: 'Europe/London'),
  (name: 'Stockholm', lat: 59.3293, lon: 18.0686, zone: 'Europe/Stockholm'),
  (name: 'Kiruna', lat: 67.8558, lon: 20.2253, zone: 'Europe/Stockholm'),
  (name: 'Tromso', lat: 69.6492, lon: 18.9553, zone: 'Europe/Oslo'),
  (
    name: 'Longyearbyen',
    lat: 78.2232,
    lon: 15.6469,
    zone: 'Arctic/Longyearbyen'
  ),
  (name: 'Reykjavik', lat: 64.1466, lon: -21.9426, zone: 'Atlantic/Reykjavik'),
  (
    name: 'Ushuaia',
    lat: -54.8019,
    lon: -68.303,
    zone: 'America/Argentina/Ushuaia'
  ),
  (name: 'McMurdo', lat: -77.8419, lon: 166.6863, zone: 'Antarctica/McMurdo'),
];

String clock(DateTime? instant, String zoneId) {
  if (instant == null) return '-';
  final local = tz.TZDateTime.from(instant, tz.getLocation(zoneId));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String rawState(Site site, DateTime date) {
  final solar = SolarTime(date, adhan.Coordinates(site.lat, site.lon));
  final rise = solar.sunrise.isFinite;
  final set = solar.sunset.isFinite;
  if (!rise || !set) return 'no_sunrise_or_sunset';
  final fajr = solar.hourAngle(-18, false).isFinite;
  final isha = solar.hourAngle(-17, true).isFinite;
  return 'solar_${fajr ? 'fajr' : 'no_fajr'}_'
      '${isha ? 'isha' : 'no_isha'}';
}

DateTime? rawTwilight(Site site, DateTime date, double angle,
    {required bool afterTransit}) {
  final value = SolarTime(date, adhan.Coordinates(site.lat, site.lon))
      .hourAngle(-angle, afterTransit);
  return value.isFinite
      ? TimeComponents.fromDouble(value).dateComponents(date)
      : null;
}

PrayerDay? day(Site site, DateTime date, LatitudeRule? rule) {
  try {
    return prayerTimesForDate(
      PrayerCoordinates(site.lat, site.lon),
      date,
      zoneId: site.zone,
      preferences: PrayerCalculationPreferences(latitudeRuleOverride: rule),
    );
  } on PrayerCalculationFailure {
    return null;
  }
}

String status(Site site, DateTime date) {
  try {
    prayerTimesForDate(PrayerCoordinates(site.lat, site.lon), date,
        zoneId: site.zone);
    return 'ok';
  } on PrayerCalculationFailure catch (failure) {
    return failure.code;
  }
}

void main() {
  tzdata.initializeTimeZones();
  final dates = <DateTime>[
    DateTime.utc(2025, 3, 20),
    DateTime.utc(2025, 6, 21),
    DateTime.utc(2025, 9, 22),
    DateTime.utc(2025, 12, 21),
    DateTime.utc(2026, 6, 21),
  ];
  print('city,date,raw_state,default_rule,default_status,default_fajr,'
      'default_sunrise,default_maghrib,default_isha,isha_next_civil_day,'
      'gap_to_next_fajr_minutes,raw_fajr,raw_isha,'
      'middle_fajr,seventh_fajr,angle_fajr,middle_isha,seventh_isha,angle_isha');
  for (final site in sites) {
    for (final date in dates) {
      final coordinates = PrayerCoordinates(site.lat, site.lon);
      final selected = const PrayerCalculationPreferences()
          .resolve(coordinates)
          .latitudeRule;
      final current = day(site, date, null);
      final tomorrow = day(site, date.add(const Duration(days: 1)), null);
      final middle = day(site, date, LatitudeRule.middleOfNight);
      final seventh = day(site, date, LatitudeRule.seventhOfNight);
      final angle = day(site, date, LatitudeRule.twilightAngle);
      final ishaLocal = current == null
          ? null
          : tz.TZDateTime.from(current.isha, tz.getLocation(site.zone));
      final ishaNextDay = ishaLocal == null
          ? '-'
          : (ishaLocal.year != date.year ||
                  ishaLocal.month != date.month ||
                  ishaLocal.day != date.day)
              .toString();
      final gap = current == null || tomorrow == null
          ? '-'
          : tomorrow.fajr.difference(current.isha).inMinutes.toString();
      print('${site.name},${date.toIso8601String().substring(0, 10)},'
          '${rawState(site, date)},${selected.name},'
          '${status(site, date)},'
          '${clock(current?.fajr, site.zone)},'
          '${clock(current?.sunrise, site.zone)},'
          '${clock(current?.maghrib, site.zone)},'
          '${clock(current?.isha, site.zone)},$ishaNextDay,$gap,'
          '${clock(rawTwilight(site, date, 18, afterTransit: false), site.zone)},'
          '${clock(rawTwilight(site, date, 17, afterTransit: true), site.zone)},'
          '${clock(middle?.fajr, site.zone)},'
          '${clock(seventh?.fajr, site.zone)},'
          '${clock(angle?.fajr, site.zone)},'
          '${clock(middle?.isha, site.zone)},'
          '${clock(seventh?.isha, site.zone)},'
          '${clock(angle?.isha, site.zone)}');
    }
  }

  print('TRANSITIONS');
  print('city,date,from,to');
  for (final site in sites) {
    var previous = rawState(site, DateTime.utc(2025));
    for (var index = 1; index < 365; index++) {
      final date = DateTime.utc(2025, 1, 1 + index);
      final current = rawState(site, date);
      if (current == previous) continue;
      print('${site.name},${date.toIso8601String().substring(0, 10)},'
          '$previous,$current');
      previous = current;
    }
  }

  print('MARKER_COUNTS');
  print('city,missing_fajr_unmarked,missing_isha_unmarked,'
      'natural_fajr_marked,natural_isha_marked');
  for (final site in sites) {
    var missingFajrUnmarked = 0;
    var missingIshaUnmarked = 0;
    var naturalFajrMarked = 0;
    var naturalIshaMarked = 0;
    for (var index = 0; index < 365; index++) {
      final date = DateTime.utc(2025, 1, 1 + index);
      final result = day(site, date, null);
      if (result == null) continue;
      final naturalFajr =
          rawTwilight(site, date, 18, afterTransit: false) != null;
      final naturalIsha =
          rawTwilight(site, date, 17, afterTransit: true) != null;
      if (!naturalFajr && !result.isEstimated(PrayerEvent.fajr)) {
        missingFajrUnmarked++;
      }
      if (!naturalIsha && !result.isEstimated(PrayerEvent.isha)) {
        missingIshaUnmarked++;
      }
      if (naturalFajr && result.isEstimated(PrayerEvent.fajr)) {
        naturalFajrMarked++;
      }
      if (naturalIsha && result.isEstimated(PrayerEvent.isha)) {
        naturalIshaMarked++;
      }
    }
    print('${site.name},$missingFajrUnmarked,$missingIshaUnmarked,'
        '$naturalFajrMarked,$naturalIshaMarked');
  }
  print('ENGINE_TRANSITIONS');
  print('city,date,from,to');
  for (final site in sites) {
    var previous = status(site, DateTime.utc(2025));
    for (var index = 1; index < 365; index++) {
      final date = DateTime.utc(2025, 1, 1 + index);
      final current = status(site, date);
      if (current == previous) continue;
      print('${site.name},${date.toIso8601String().substring(0, 10)},'
          '$previous,$current');
      previous = current;
    }
  }
}
