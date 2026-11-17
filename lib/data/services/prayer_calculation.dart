import 'package:adhan/adhan.dart' as adhan;
// The pinned adhan release exposes no partial-event API. These internals use
// its exact solar model and rounding; parity tests guard this adapter.
// ignore: implementation_imports
import 'package:adhan/src/data/calendar_util.dart';
// ignore: implementation_imports
import 'package:adhan/src/data/time_components.dart';
// ignore: implementation_imports
import 'package:adhan/src/internal/solar_time.dart';
// ignore: implementation_imports
import 'package:adhan/src/madhab.dart';

import 'umm_al_qura_ramadan.dart';

enum PrayerEvent { fajr, sunrise, dhuhr, asr, maghrib, isha }

enum PrayerMethod { turkey, muslimWorldLeague, ummAlQura, egyptian, karachi }

enum AsrSchool { standard, hanafi }

enum LatitudeRule { middleOfNight, seventhOfNight, twilightAngle }

enum PrayerTimeOrigin {
  astronomical,
  fixedInterval,
  highLatitudeEstimate,
  unavailable,
}

class PrayerTimeResult {
  const PrayerTimeResult({
    required this.origin,
    this.instant,
    this.astronomicalInstant,
    this.methodOffsetMinutes = 0,
    this.manualOffsetMinutes = 0,
    this.unavailableReason,
  });

  final PrayerTimeOrigin origin;
  final DateTime? instant;
  final DateTime? astronomicalInstant;
  final int methodOffsetMinutes;
  final int manualOffsetMinutes;
  final String? unavailableReason;

  bool get isAvailable => instant != null;
  bool get isEstimated => origin == PrayerTimeOrigin.highLatitudeEstimate;
}

class PrayerDayResult {
  const PrayerDayResult({
    required this.coordinates,
    required this.date,
    required this.zoneId,
    required this.profile,
    required this.times,
  });

  final PrayerCoordinates coordinates;
  final DateTime date;
  final String zoneId;
  final PrayerCalculationProfile profile;
  final Map<PrayerEvent, PrayerTimeResult> times;

  PrayerTimeResult forEvent(PrayerEvent event) => times[event]!;
  DateTime? timeFor(PrayerEvent event) => forEvent(event).instant;
  bool isEstimated(PrayerEvent event) => forEvent(event).isEstimated;
  bool get isComplete => times.values.every((time) => time.isAvailable);

  PrayerDay? get completeDay {
    if (!isComplete) return null;
    return PrayerDay(
      coordinates: coordinates,
      date: date,
      zoneId: zoneId,
      profile: profile,
      fajr: timeFor(PrayerEvent.fajr)!,
      sunrise: timeFor(PrayerEvent.sunrise)!,
      dhuhr: timeFor(PrayerEvent.dhuhr)!,
      asr: timeFor(PrayerEvent.asr)!,
      maghrib: timeFor(PrayerEvent.maghrib)!,
      isha: timeFor(PrayerEvent.isha)!,
      estimatedEvents: {
        for (final event in PrayerEvent.values)
          if (isEstimated(event)) event,
      },
    );
  }
}

class PrayerCoordinates {
  const PrayerCoordinates(this.latitude, this.longitude, {this.countryCode});

  final double latitude;
  final double longitude;
  final String? countryCode;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}

class PrayerCalculationPreferences {
  const PrayerCalculationPreferences({
    this.methodOverride,
    this.asrSchool = AsrSchool.standard,
    this.latitudeRuleOverride,
    this.minuteOffsets = const {},
  });

  final PrayerMethod? methodOverride;
  final AsrSchool asrSchool;
  final LatitudeRule? latitudeRuleOverride;
  final Map<PrayerEvent, int> minuteOffsets;

  PrayerCalculationProfile resolve(PrayerCoordinates coordinates) {
    final country = coordinates.countryCode?.toUpperCase();
    final suggestedMethod = switch (country) {
      'TR' => PrayerMethod.turkey,
      'SA' => PrayerMethod.ummAlQura,
      _ => PrayerMethod.muslimWorldLeague,
    };
    // Application fallback: the tested 51–59°N cities otherwise collapse
    // Isha onto next-day Fajr in summer. This is not a universal ruling.
    final suggestedLatitudeRule = coordinates.latitude.abs() >= 48
        ? LatitudeRule.seventhOfNight
        : LatitudeRule.middleOfNight;
    return PrayerCalculationProfile(
      method: methodOverride ?? suggestedMethod,
      asrSchool: asrSchool,
      latitudeRule: latitudeRuleOverride ?? suggestedLatitudeRule,
      minuteOffsets: Map.unmodifiable(minuteOffsets),
      isAutomaticMethod: methodOverride == null,
    );
  }
}

class PrayerCalculationProfile {
  const PrayerCalculationProfile({
    required this.method,
    required this.asrSchool,
    required this.latitudeRule,
    required this.minuteOffsets,
    required this.isAutomaticMethod,
  });

  final PrayerMethod method;
  final AsrSchool asrSchool;
  final LatitudeRule latitudeRule;
  final Map<PrayerEvent, int> minuteOffsets;
  final bool isAutomaticMethod;

  String get methodName => switch (method) {
        PrayerMethod.turkey => 'رئاسة الشؤون الدينية التركية',
        PrayerMethod.muslimWorldLeague => 'رابطة العالم الإسلامي',
        PrayerMethod.ummAlQura => 'أم القرى',
        PrayerMethod.egyptian => 'الهيئة المصرية العامة للمساحة',
        PrayerMethod.karachi => 'جامعة العلوم الإسلامية بكراتشي',
      };
}

class PrayerCalculationFailure implements Exception {
  const PrayerCalculationFailure(this.code);

  final String code;
}

/// All times are UTC instants. The IANA zone is for the date and presentation.
class PrayerDay {
  const PrayerDay({
    required this.coordinates,
    required this.date,
    required this.zoneId,
    required this.profile,
    required this.fajr,
    required this.sunrise,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.isha,
    this.estimatedEvents = const {},
  });

  final PrayerCoordinates coordinates;
  final DateTime date;
  final String zoneId;
  final PrayerCalculationProfile profile;
  final DateTime fajr;
  final DateTime sunrise;
  final DateTime dhuhr;
  final DateTime asr;
  final DateTime maghrib;
  final DateTime isha;
  final Set<PrayerEvent> estimatedEvents;

  bool isEstimated(PrayerEvent event) => estimatedEvents.contains(event);

  DateTime timeFor(PrayerEvent event) => switch (event) {
        PrayerEvent.fajr => fajr,
        PrayerEvent.sunrise => sunrise,
        PrayerEvent.dhuhr => dhuhr,
        PrayerEvent.asr => asr,
        PrayerEvent.maghrib => maghrib,
        PrayerEvent.isha => isha,
      };

  PrayerEvent? nextPrayer(DateTime now) {
    for (final event in PrayerEvent.values) {
      if (timeFor(event).isAfter(now)) return event;
    }
    return null;
  }

  PrayerEvent? currentPrayer(DateTime now) {
    for (final event in PrayerEvent.values.reversed) {
      if (!timeFor(event).isAfter(now)) return event;
    }
    return null;
  }
}

abstract class PrayerCalculationEngine {
  PrayerDay calculate({
    required PrayerCoordinates coordinates,
    required DateTime date,
    required String zoneId,
    required PrayerCalculationProfile profile,
  });

  PrayerDayResult calculatePartial({
    required PrayerCoordinates coordinates,
    required DateTime date,
    required String zoneId,
    required PrayerCalculationProfile profile,
  });
}

class AdhanPrayerCalculationEngine implements PrayerCalculationEngine {
  const AdhanPrayerCalculationEngine();

  adhan.CalculationMethod _method(PrayerMethod method) => switch (method) {
        PrayerMethod.turkey => adhan.CalculationMethod.turkey,
        PrayerMethod.muslimWorldLeague =>
          adhan.CalculationMethod.muslim_world_league,
        PrayerMethod.ummAlQura => adhan.CalculationMethod.umm_al_qura,
        PrayerMethod.egyptian => adhan.CalculationMethod.egyptian,
        PrayerMethod.karachi => adhan.CalculationMethod.karachi,
      };

  adhan.CalculationParameters _parameters(
      PrayerCalculationProfile profile, DateTime date) {
    final params = _method(profile.method).getParameters()
      ..madhab = profile.asrSchool == AsrSchool.hanafi
          ? adhan.Madhab.hanafi
          : adhan.Madhab.shafi
      ..highLatitudeRule = switch (profile.latitudeRule) {
        LatitudeRule.middleOfNight =>
          adhan.HighLatitudeRule.middle_of_the_night,
        LatitudeRule.seventhOfNight =>
          adhan.HighLatitudeRule.seventh_of_the_night,
        LatitudeRule.twilightAngle => adhan.HighLatitudeRule.twilight_angle,
      }
      ..adjustments = adhan.PrayerAdjustments(
        fajr: profile.minuteOffsets[PrayerEvent.fajr] ?? 0,
        sunrise: profile.minuteOffsets[PrayerEvent.sunrise] ?? 0,
        dhuhr: profile.minuteOffsets[PrayerEvent.dhuhr] ?? 0,
        asr: profile.minuteOffsets[PrayerEvent.asr] ?? 0,
        maghrib: profile.minuteOffsets[PrayerEvent.maghrib] ?? 0,
        isha: profile.minuteOffsets[PrayerEvent.isha] ?? 0,
      );
    if (profile.method == PrayerMethod.ummAlQura &&
        isUmmAlQuraRamadanDate(date)) {
      params.ishaInterval = 120;
    }
    return params;
  }

  @override
  PrayerDayResult calculatePartial({
    required PrayerCoordinates coordinates,
    required DateTime date,
    required String zoneId,
    required PrayerCalculationProfile profile,
  }) {
    if (!coordinates.isValid) throw const PrayerCalculationFailure('location');
    final civilDate = DateTime.utc(date.year, date.month, date.day);
    final params = _parameters(profile, civilDate);
    final point =
        adhan.Coordinates(coordinates.latitude, coordinates.longitude);
    final solar = SolarTime(civilDate, point);
    final tomorrow = SolarTime(
        DateTime.utc(civilDate.year, civilDate.month, civilDate.day + 1),
        point);

    DateTime? raw(double value) => value.isFinite
        ? TimeComponents.fromDouble(value).dateComponents(civilDate).toUtc()
        : null;

    final rawTimes = <PrayerEvent, DateTime?>{
      PrayerEvent.fajr: raw(solar.hourAngle(-params.fajrAngle, false)),
      PrayerEvent.sunrise: raw(solar.sunrise),
      PrayerEvent.dhuhr: raw(solar.transit),
      PrayerEvent.asr: raw(solar.afternoon(params.madhab.getShadowLength())),
      PrayerEvent.maghrib: raw(solar.sunset),
      PrayerEvent.isha: params.ishaInterval > 0
          ? null
          : raw(solar.hourAngle(-params.ishaAngle!, true)),
    };

    // adhan needs tomorrow's sunrise for its night bound. A missing future
    // sign must not erase today's independently calculable solar events.
    adhan.PrayerTimes? full;
    if (solar.sunrise.isFinite &&
        solar.sunset.isFinite &&
        tomorrow.sunrise.isFinite) {
      full = adhan.PrayerTimes(
        point,
        adhan.DateComponents(civilDate.year, civilDate.month, civilDate.day),
        params,
      );
    }

    int methodOffset(PrayerEvent event) => switch (event) {
          PrayerEvent.fajr => params.methodAdjustments.fajr,
          PrayerEvent.sunrise => params.methodAdjustments.sunrise,
          PrayerEvent.dhuhr => params.methodAdjustments.dhuhr,
          PrayerEvent.asr => params.methodAdjustments.asr,
          PrayerEvent.maghrib => params.methodAdjustments.maghrib,
          PrayerEvent.isha => params.methodAdjustments.isha,
        };

    DateTime adjusted(DateTime base, PrayerEvent event) =>
        CalendarUtil.roundedMinute(base.add(Duration(
          minutes: methodOffset(event) + (profile.minuteOffsets[event] ?? 0),
        ))).toUtc();

    DateTime? fullTime(PrayerEvent event) {
      if (full == null) return null;
      return switch (event) {
        PrayerEvent.fajr => full.fajr.toUtc(),
        PrayerEvent.sunrise => full.sunrise.toUtc(),
        PrayerEvent.dhuhr => full.dhuhr.toUtc(),
        PrayerEvent.asr => full.asr.toUtc(),
        PrayerEvent.maghrib => full.maghrib.toUtc(),
        PrayerEvent.isha => full.isha.toUtc(),
      };
    }

    final times = <PrayerEvent, PrayerTimeResult>{};
    for (final event in PrayerEvent.values) {
      final original = rawTimes[event];
      final transit = rawTimes[PrayerEvent.dhuhr];
      final sunset = rawTimes[PrayerEvent.maghrib];
      final invalidAsr = event == PrayerEvent.asr &&
          original != null &&
          ((transit != null && !original.isAfter(transit)) ||
              (sunset != null && !original.isBefore(sunset)));
      final fixed = event == PrayerEvent.isha && params.ishaInterval > 0;
      final base = fixed && rawTimes[PrayerEvent.maghrib] != null
          ? rawTimes[PrayerEvent.maghrib]!
              .add(Duration(minutes: params.ishaInterval))
          : original;
      final actual = invalidAsr
          ? null
          : fullTime(event) ?? (base == null ? null : adjusted(base, event));
      final origin = actual == null
          ? PrayerTimeOrigin.unavailable
          : fixed
              ? PrayerTimeOrigin.fixedInterval
              : (event == PrayerEvent.fajr || event == PrayerEvent.isha) &&
                      (original == null || actual != adjusted(original, event))
                  ? PrayerTimeOrigin.highLatitudeEstimate
                  : PrayerTimeOrigin.astronomical;
      times[event] = PrayerTimeResult(
        origin: origin,
        instant: actual,
        astronomicalInstant: original,
        methodOffsetMinutes: methodOffset(event),
        manualOffsetMinutes: profile.minuteOffsets[event] ?? 0,
        unavailableReason: actual == null
            ? invalidAsr
                ? 'inconsistent_solar_geometry'
                : 'solar_sign_unavailable'
            : null,
      );
    }
    return PrayerDayResult(
      coordinates: coordinates,
      date: civilDate,
      zoneId: zoneId,
      profile: profile,
      times: Map.unmodifiable(times),
    );
  }

  @override
  PrayerDay calculate({
    required PrayerCoordinates coordinates,
    required DateTime date,
    required String zoneId,
    required PrayerCalculationProfile profile,
  }) {
    if (!coordinates.isValid) throw const PrayerCalculationFailure('location');
    final method = _method(profile.method);
    final params = _parameters(profile, date);
    try {
      final result = adhan.PrayerTimes(
        adhan.Coordinates(coordinates.latitude, coordinates.longitude),
        adhan.DateComponents(date.year, date.month, date.day),
        params,
      );
      // A change in the high-latitude rule means the library substituted a
      // rule-based twilight time instead of the astronomical angle result.
      final alternate = method.getParameters()
        ..madhab = params.madhab
        ..adjustments = params.adjustments
        ..ishaInterval = params.ishaInterval
        ..highLatitudeRule = profile.latitudeRule == LatitudeRule.middleOfNight
            ? adhan.HighLatitudeRule.seventh_of_the_night
            : adhan.HighLatitudeRule.middle_of_the_night;
      final probe = adhan.PrayerTimes(
        adhan.Coordinates(coordinates.latitude, coordinates.longitude),
        adhan.DateComponents(date.year, date.month, date.day),
        alternate,
      );
      final estimated = <PrayerEvent>{
        if (result.fajr.toUtc() != probe.fajr.toUtc()) PrayerEvent.fajr,
        if (params.ishaInterval == 0 &&
            result.isha.toUtc() != probe.isha.toUtc())
          PrayerEvent.isha,
      };
      final day = PrayerDay(
        coordinates: coordinates,
        date: DateTime.utc(date.year, date.month, date.day),
        zoneId: zoneId,
        profile: profile,
        fajr: result.fajr.toUtc(),
        sunrise: result.sunrise.toUtc(),
        dhuhr: result.dhuhr.toUtc(),
        asr: result.asr.toUtc(),
        maghrib: result.maghrib.toUtc(),
        isha: result.isha.toUtc(),
        estimatedEvents: Set.unmodifiable(estimated),
      );
      final ordered = PrayerEvent.values.map(day.timeFor).toList();
      for (var i = 1; i < ordered.length; i++) {
        if (!ordered[i].isAfter(ordered[i - 1])) {
          throw const PrayerCalculationFailure('order');
        }
      }
      return day;
    } on PrayerCalculationFailure {
      rethrow;
    } on ArgumentError {
      // Polar day/night is unresolved by adhan. Do not invent a time.
      throw const PrayerCalculationFailure('unresolved_solar_day');
    }
  }
}
