part of 'prayer_viewmodel.dart';

// Keep preview construction private so only verified snapshots can be applied.
enum LocationApplicationResult {
  applied,
  appliedWithNotificationWarning,
  rejected,
}

enum LocationImpactApplyStatus {
  applied,
  appliedWithNotificationWarning,
  reviewRequired,
  rejected,
}

enum CalculationMethodApplyStatus {
  applied,
  appliedWithNotificationWarning,
  reviewRequired,
  rejected,
  persistenceIndeterminate,
}

class LocationImpactPreview {
  const LocationImpactPreview._({
    required this.candidate,
    required this.currentLocation,
    required this.currentDay,
    required this.proposedDay,
    required this.comparisonDate,
    required this.currentMethodName,
    required this.proposedMethodName,
    required this.isAutomaticMethod,
    required this.timezonesDiffer,
    required this.isDayBoundary,
    required String fingerprint,
    required _PreparedLocation prepared,
  })  : _fingerprint = fingerprint,
        _prepared = prepared;

  bool get isFirstLocation => currentDay == null;

  final LocationData candidate;
  final LocationData? currentLocation;
  final PrayerDayResult? currentDay;
  final PrayerDayResult proposedDay;
  final DateTime comparisonDate;
  final String? currentMethodName;
  final String proposedMethodName;
  final bool isAutomaticMethod;
  final bool timezonesDiffer;
  final bool isDayBoundary;
  final String _fingerprint;
  final _PreparedLocation _prepared;
}

class LocationImpactApplyResult {
  const LocationImpactApplyResult(this.status, {this.updatedPreview});

  final LocationImpactApplyStatus status;
  final LocationImpactPreview? updatedPreview;
}

class CalculationMethodImpactPreview {
  const CalculationMethodImpactPreview._({
    required this.currentPreferences,
    required this.proposedPreferences,
    required this.currentDay,
    required this.proposedDay,
    required this.currentLocation,
    required this.comparisonDate,
    required this.currentIsAutomatic,
    required this.proposedIsAutomatic,
    required this.timesUnchanged,
    required String fingerprint,
    required String activeContextFingerprint,
    required _PreparedLocation prepared,
  })  : _fingerprint = fingerprint,
        _activeContextFingerprint = activeContextFingerprint,
        _prepared = prepared;

  final PrayerCalculationPreferences currentPreferences;
  final PrayerCalculationPreferences proposedPreferences;
  final PrayerDayResult currentDay;
  final PrayerDayResult proposedDay;
  final String currentLocation;
  final DateTime comparisonDate;
  final bool currentIsAutomatic;
  final bool proposedIsAutomatic;
  final bool timesUnchanged;
  final String _fingerprint;
  final String _activeContextFingerprint;
  final _PreparedLocation _prepared;
}

class CalculationMethodApplyResult {
  const CalculationMethodApplyResult(
    this.status, {
    this.updatedPreview,
    this.methodOverride,
  });

  final CalculationMethodApplyStatus status;
  final CalculationMethodImpactPreview? updatedPreview;
  final PrayerMethod? methodOverride;
}

class CalculationMethodFlowResult {
  const CalculationMethodFlowResult({
    required this.methodOverride,
    required this.notificationWarning,
  });

  final PrayerMethod? methodOverride;
  final bool notificationWarning;
}

class CalculationMethodPreparationFailure implements Exception {
  const CalculationMethodPreparationFailure(this.code);

  final String code;
}

class _PreparedLocation {
  const _PreparedLocation({
    required this.timeline,
    required this.day,
    required this.calculatedDate,
    required this.preferences,
  });

  final PrayerEventTimeline timeline;
  final PrayerDayResult day;
  final DateTime calculatedDate;
  final PrayerCalculationPreferences preferences;
}

/// Computes previews from one snapshot, without storing or publishing changes.
class _PrayerImpactBuilder {
  const _PrayerImpactBuilder({
    required this.engine,
    required this.city,
    required this.sequence,
    required this.locationFingerprint,
  });

  final PrayerCalculationEngine engine;
  final String city;
  final int sequence;
  final String locationFingerprint;

  CalculationMethodImpactPreview method({
    required PrayerMethod? methodOverride,
    required PrayerDayResult current,
    required PrayerCalculationPreferences currentPreferences,
    required DateTime now,
    required DateTime comparisonDate,
    required String activeContextFingerprint,
  }) {
    final proposedPreferences = PrayerCalculationPreferences(
      methodOverride: methodOverride,
      asrSchool: currentPreferences.asrSchool,
      latitudeRuleOverride: currentPreferences.latitudeRuleOverride,
      minuteOffsets: Map.unmodifiable(currentPreferences.minuteOffsets),
    );
    final prepared = _prepareCalculationForPreferences(
      current: current,
      preferences: proposedPreferences,
      now: now,
    );
    if (DateTime.utc(
          prepared.calculatedDate.year,
          prepared.calculatedDate.month,
          prepared.calculatedDate.day,
        ) !=
        comparisonDate) {
      throw const CalculationMethodPreparationFailure('date_changed');
    }
    final currentComparisonDay = engine.calculatePartial(
      coordinates: current.coordinates,
      date: DateTime.utc(
        comparisonDate.year,
        comparisonDate.month,
        comparisonDate.day,
      ),
      zoneId: current.zoneId,
      profile: current.profile,
    );
    final timesUnchanged = PrayerEvent.values.every(
      (event) =>
          currentComparisonDay.timeFor(event) == prepared.day.timeFor(event),
    );
    final fingerprint = [
      sequence,
      activeContextFingerprint,
      _settingsFingerprint(currentPreferences),
      _settingsFingerprint(proposedPreferences),
      _calculationDayFingerprint(currentComparisonDay),
      _calculationDayFingerprint(prepared.day),
      prepared.calculatedDate.toIso8601String(),
    ].join('::');
    return CalculationMethodImpactPreview._(
      currentPreferences: currentPreferences,
      proposedPreferences: proposedPreferences,
      currentDay: currentComparisonDay,
      proposedDay: prepared.day,
      currentLocation: city,
      comparisonDate: comparisonDate,
      currentIsAutomatic: currentComparisonDay.profile.isAutomaticMethod,
      proposedIsAutomatic: prepared.day.profile.isAutomaticMethod,
      timesUnchanged: timesUnchanged,
      fingerprint: fingerprint,
      activeContextFingerprint: activeContextFingerprint,
      prepared: prepared,
    );
  }

  _PreparedLocation _prepareCalculationForPreferences({
    required PrayerDayResult current,
    required PrayerCalculationPreferences preferences,
    required DateTime now,
  }) {
    final zone = PrayerLocationZone.fromVerifiedId(current.zoneId);
    final localNow = tz.TZDateTime.from(now, zone);
    final timeline = PrayerEventTimeline.build(
      coordinates: current.coordinates,
      now: now,
      zoneId: zone.name,
      preferences: preferences,
      engine: engine,
      futureDays: 1,
    );
    final date = DateTime(localNow.year, localNow.month, localNow.day);
    final day = timeline.days[DateTime.utc(date.year, date.month, date.day)];
    final expectedProfile = preferences.resolve(current.coordinates);
    if (day == null ||
        day.zoneId != current.zoneId ||
        day.coordinates.latitude != current.coordinates.latitude ||
        day.coordinates.longitude != current.coordinates.longitude ||
        day.profile.method != expectedProfile.method ||
        day.profile.asrSchool != preferences.asrSchool ||
        day.profile.latitudeRule != expectedProfile.latitudeRule ||
        day.profile.isAutomaticMethod != expectedProfile.isAutomaticMethod ||
        day.profile.minuteOffsets.length !=
            expectedProfile.minuteOffsets.length ||
        expectedProfile.minuteOffsets.entries.any(
          (entry) => day.profile.minuteOffsets[entry.key] != entry.value,
        )) {
      throw const PrayerCalculationFailure(
        'prepared_calculation_does_not_match_preferences',
      );
    }
    return _PreparedLocation(
      timeline: timeline,
      day: day,
      calculatedDate: date,
      preferences: preferences,
    );
  }

  String _settingsFingerprint(PrayerCalculationPreferences preferences) {
    final offsets = preferences.minuteOffsets.entries.toList()
      ..sort((a, b) => a.key.index.compareTo(b.key.index));
    return [
      preferences.methodOverride?.name,
      preferences.asrSchool.name,
      preferences.latitudeRuleOverride?.name,
      for (final entry in offsets) '${entry.key.name}:${entry.value}',
    ].join('|');
  }

  static String _calculationDayFingerprint(PrayerDayResult day,
          {bool includeCountry = true}) =>
      [
        day.date.toIso8601String(),
        day.zoneId,
        day.coordinates.latitude,
        day.coordinates.longitude,
        if (includeCountry) day.coordinates.countryCode,
        day.profile.method.name,
        day.profile.asrSchool.name,
        day.profile.latitudeRule.name,
        day.profile.isAutomaticMethod,
        for (final event in PrayerEvent.values)
          '${event.name}:${day.timeFor(event)?.toUtc().microsecondsSinceEpoch ?? 'unavailable'}',
      ].join('|');

  LocationImpactPreview location({
    required LocationData candidate,
    required _PreparedLocation prepared,
    required PrayerDayResult? current,
    required LocationData? currentLocation,
  }) {
    if (current == null) {
      return LocationImpactPreview._(
        candidate: candidate,
        currentLocation: null,
        currentDay: null,
        proposedDay: prepared.day,
        comparisonDate: prepared.day.date,
        currentMethodName: null,
        proposedMethodName: prepared.day.profile.methodName,
        isAutomaticMethod: prepared.day.profile.isAutomaticMethod,
        timezonesDiffer: false,
        isDayBoundary: false,
        fingerprint: _previewFingerprint(
          candidate: candidate,
          current: null,
          proposed: prepared.day,
          prepared: prepared,
          comparisonDate: prepared.day.date,
        ),
        prepared: prepared,
      );
    }
    if (currentLocation == null) {
      throw const LocationCandidateFailure('current_location_unavailable');
    }
    final comparisonDate = DateTime.utc(
      current.date.year,
      current.date.month,
      current.date.day,
    );
    final currentComparisonDay = engine.calculatePartial(
      coordinates: current.coordinates,
      date: comparisonDate,
      zoneId: current.zoneId,
      profile: current.profile,
    );
    final proposedComparisonDay = engine.calculatePartial(
      coordinates: prepared.day.coordinates,
      date: comparisonDate,
      zoneId: prepared.day.zoneId,
      profile: prepared.day.profile,
    );
    final fingerprint = _previewFingerprint(
      candidate: candidate,
      current: currentComparisonDay,
      proposed: proposedComparisonDay,
      prepared: prepared,
      comparisonDate: comparisonDate,
    );
    return LocationImpactPreview._(
      candidate: candidate,
      currentLocation: currentLocation,
      currentDay: currentComparisonDay,
      proposedDay: proposedComparisonDay,
      comparisonDate: comparisonDate,
      currentMethodName: current.profile.methodName,
      proposedMethodName: prepared.day.profile.methodName,
      isAutomaticMethod: prepared.day.profile.isAutomaticMethod,
      timezonesDiffer: current.zoneId != prepared.day.zoneId,
      isDayBoundary: current.date.year != prepared.day.date.year ||
          current.date.month != prepared.day.date.month ||
          current.date.day != prepared.day.date.day,
      fingerprint: fingerprint,
      prepared: prepared,
    );
  }

  String _previewFingerprint({
    required LocationData candidate,
    required PrayerDayResult? current,
    required PrayerDayResult proposed,
    required _PreparedLocation prepared,
    required DateTime comparisonDate,
  }) {
    // Location previews historically compare country in the candidate context.
    String dayFingerprint(PrayerDayResult day) =>
        _calculationDayFingerprint(day, includeCountry: false);
    final pref = prepared.preferences;
    return [
      sequence,
      comparisonDate.toIso8601String(),
      locationFingerprint,
      '${candidate.latitude}|${candidate.longitude}|${candidate.city}|${candidate.region}|${candidate.countryCode}|${candidate.zoneId}|${candidate.isManual}',
      'preferences:${pref.methodOverride?.name}|${pref.asrSchool.name}|${pref.latitudeRuleOverride?.name}|${pref.minuteOffsets.entries.map((e) => '${e.key.name}=${e.value}').toList()}',
      'preparedDate:${prepared.day.date.toIso8601String()}',
      current == null ? 'first-location' : dayFingerprint(current),
      dayFingerprint(proposed),
    ].join('::');
  }

  static tz.Location validateLocation(LocationData candidate) {
    if (!candidate.latitude.isFinite ||
        !candidate.longitude.isFinite ||
        candidate.latitude < -90 ||
        candidate.latitude > 90 ||
        candidate.longitude < -180 ||
        candidate.longitude > 180 ||
        candidate.city.trim().isEmpty) {
      throw const LocationCandidateFailure('invalid_candidate');
    }
    final zoneId = PrayerLocationZone.forCoordinates(
      candidate.latitude,
      candidate.longitude,
    );
    if (zoneId != candidate.zoneId) {
      throw const LocationCandidateFailure('zone_mismatch');
    }
    return PrayerLocationZone.fromVerifiedId(candidate.zoneId);
  }

  static _PreparedLocation prepareLocation({
    required LocationData candidate,
    required tz.Location zone,
    required PrayerCalculationPreferences preferences,
    required DateTime now,
    required PrayerCalculationEngine engine,
  }) {
    final coordinates = PrayerCoordinates(
      candidate.latitude,
      candidate.longitude,
      countryCode: candidate.countryCode,
    );
    final localNow = tz.TZDateTime.from(now, zone);
    final timeline = PrayerEventTimeline.build(
      coordinates: coordinates,
      now: now,
      zoneId: zone.name,
      preferences: preferences,
      engine: engine,
      futureDays: 1,
    );
    final calculatedDate =
        DateTime(localNow.year, localNow.month, localNow.day);
    final day = timeline
        .days[DateTime.utc(localNow.year, localNow.month, localNow.day)];
    if (day == null ||
        day.zoneId != candidate.zoneId ||
        day.coordinates.latitude != candidate.latitude ||
        day.coordinates.longitude != candidate.longitude) {
      throw StateError('Prepared prayer data does not match the candidate.');
    }
    return _PreparedLocation(
      timeline: timeline,
      day: day,
      calculatedDate: calculatedDate,
      preferences: preferences,
    );
  }
}
