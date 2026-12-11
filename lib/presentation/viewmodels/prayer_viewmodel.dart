import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:intl/intl.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/data/services/local_timezone.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_event_timeline.dart';
import 'package:prayer_times_app/data/services/prayer_location_zone.dart';
import 'package:timezone/timezone.dart' as tz;

final prayerViewModelProvider = ChangeNotifierProvider<PrayerViewModel>((ref) {
  final locationRepo = ref.watch(locationRepositoryProvider);
  final notificationService = ref.watch(notificationServiceProvider);
  return PrayerViewModel(locationRepo, notificationService);
});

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

class PrayerViewModel extends ChangeNotifier with WidgetsBindingObserver {
  final LocationRepository _locationRepo;
  final PrayerNotificationScheduler _notificationService;
  final PrayerCalculationEngine _calculationEngine;
  final Future<PrayerCalculationPreferences> Function() _loadSettings;
  final Future<void> Function(PrayerCalculationPreferences)
      _saveCalculationSettings;
  final DateTime Function() _now;
  Timer? _timer;
  Timer? _contextTimer;
  DateTime? _calculatedDate;
  DateTime? _lastSyncAttempt;
  bool _needsNotificationSync = false;
  bool _isRefreshingDate = false;
  bool _isResuming = false;
  bool _isDisposed = false;
  bool _isApplyingLocation = false;
  Future<void> _operationTail = Future<void>.value();
  final Map<String, Future<void>> _pendingRefreshes = {};
  bool _explicitPending = false;
  bool _storageReadFailed = false;
  PrayerCoordinates? _settingsRecoveryCoordinates;

  bool get storageReadFailed => _storageReadFailed;

  void _publishStorageReadFailure() {
    if (_isDisposed) return;
    _storageReadFailed = true;
    _isLoading = false;
    // Keep the last established location/day for recovery, but the home UI
    // must not present it as current while stored preferences are unverified.
    _errorMessage = 'storage_read_failed';
    notifyListeners();
  }

  Future<void> retryStorageRead() => _refresh('storageRecovery', () async {
        _isLoading = true;
        notifyListeners();
        final day = _dayResult;
        if (day == null) {
          await _initializeNow();
        } else {
          await _calculateAndScheduleNow(
              day.coordinates.latitude, day.coordinates.longitude);
        }
      });

  // Entry points acquire the boundary; internal steps do not reacquire it.
  Future<T> _coordinate<T>(Future<T> Function() action) {
    final result = _operationTail.then((_) => action());
    _operationTail =
        result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> _refresh(String key, Future<void> Function() action) {
    if (_isDisposed) return Future<void>.value();
    final pending = _pendingRefreshes[key];
    if (pending != null) return pending;

    final refresh = _coordinate(() async {
      if (!_isDisposed) await action();
    });
    _pendingRefreshes[key] = refresh;
    unawaited(refresh.then<void>(
      (_) => _clearPendingRefresh(key, refresh),
      onError: (Object _, StackTrace __) => _clearPendingRefresh(key, refresh),
    ));
    return refresh;
  }

  void _clearPendingRefresh(String key, Future<void> refresh) {
    if (identical(_pendingRefreshes[key], refresh)) {
      _pendingRefreshes.remove(key);
    }
  }

  Future<T> _explicit<T>(Future<T> Function() action, T rejected) async {
    if (_isDisposed || _explicitPending) return rejected;
    _explicitPending = true;
    try {
      return await _coordinate(
          () async => _isDisposed ? rejected : await action());
    } finally {
      _explicitPending = false;
    }
  }

  Future<void> runSettingsUpdate(Future<void> Function() persist) =>
      _coordinate(() async {
        if (_isDisposed) return;
        try {
          await persist();
        } on SettingsPersistenceFailure catch (failure) {
          if (_isDisposed) rethrow;
          if (failure.outcome == SettingsPersistenceOutcome.partial) {
            // Reconcile only the values reloaded from storage, never the draft.
            try {
              await _synchronizeSettingsNow();
            } catch (_) {
              throw SettingsPersistenceFailure(failure.outcome,
                  synchronizationFailed: true);
            }
          } else if (failure.outcome ==
                  SettingsPersistenceOutcome.indeterminate ||
              failure.outcome == SettingsPersistenceOutcome.notStarted) {
            _publishStorageReadFailure();
          }
          rethrow;
        }
        if (_isDisposed) return;
        await _synchronizeSettingsNow();
      });

  Future<void> _synchronizeSettingsNow() async {
    final coordinates = _dayResult?.coordinates ?? _settingsRecoveryCoordinates;
    if (coordinates == null) return;
    // A calculation failure clears the displayed day. Retain only the last
    // established coordinates so an explicit Save retry can synchronize again.
    _settingsRecoveryCoordinates = coordinates;
    await _calculateAndScheduleNow(coordinates.latitude, coordinates.longitude,
        propagateSyncError: true);
    _settingsRecoveryCoordinates = null;
  }

  int _locationRequestSequence = 0;
  int _calculationSequence = 0;

  bool _isLoading = true;
  String _city = '... جاري تحديد الموقع';
  String? _countryCode;
  String? _region;
  String? _zoneId;
  bool _usingManualLocation = false;
  String _hijriDate = '...';
  PrayerDay? _prayerTimes;
  PrayerDayResult? _dayResult;
  PrayerEventTimeline? _timeline;
  PrayerEvent? _nextPrayer;
  DateTime? _nextPrayerDate;
  String _nextPrayerName = '...';
  Duration _timeUntilNextPrayer = Duration.zero;
  String _errorMessage = '';

  bool get isLoading => _isLoading;
  String get city => _city;
  bool get isManualLocation => _usingManualLocation;
  String get hijriDate => _hijriDate;
  PrayerDay? get prayerTimes => _prayerTimes;
  PrayerDayResult? get dayResult => _dayResult;
  PrayerEventTimeline? get timeline => _timeline;
  PrayerEvent? get nextPrayer => _nextPrayer;
  DateTime? get nextPrayerTime => _timeline?.nextAfter(_now())?.when;
  bool isNextEventOnDisplayedDate(PrayerEvent event) =>
      _nextPrayer == event && _nextPrayerDate == _dayResult?.date;
  bool isEventPastOnDisplayedDate(PrayerEvent event) {
    final instant = _dayResult?.timeFor(event);
    return instant != null && !instant.isAfter(_now());
  }

  String get calculationMethodName => _dayResult?.profile.methodName ?? '';
  String? get appliedRegion => _region;
  String? get appliedCountryCode => _countryCode;
  String? get appliedZoneId => _zoneId;
  LocationData? get currentLocationData {
    final day = _dayResult;
    final zone = _zoneId;
    if (day == null || zone == null) return null;
    return LocationData(
      latitude: day.coordinates.latitude,
      longitude: day.coordinates.longitude,
      city: _city,
      zoneId: zone,
      countryCode: _countryCode,
      region: _region,
      isManual: _usingManualLocation,
    );
  }

  String get nextPrayerName => _nextPrayerName;
  Duration get timeUntilNextPrayer => _timeUntilNextPrayer;
  String get errorMessage => _errorMessage;
  bool get isApplyingLocation => _isApplyingLocation;
  bool get notificationSyncPending => _needsNotificationSync;

  /// Calculates one civil day with the active production inputs and engine.
  ///
  /// This is a read-only projection for date browsing; it does not update the
  /// live day, countdown, timer, or notification schedule.
  PrayerDayResult? dayResultForDate(DateTime date) {
    final current = _dayResult;
    if (current == null) return null;
    return _calculationEngine.calculatePartial(
      coordinates: current.coordinates,
      date: DateTime.utc(date.year, date.month, date.day),
      zoneId: current.zoneId,
      profile: current.profile,
    );
  }

  /// Formats the Hijri projection for a civil date in the active location zone.
  String hijriDateForDate(DateTime date) {
    final current = _dayResult;
    if (current == null) return '';
    final zone = tz.getLocation(current.zoneId);
    final localDate = tz.TZDateTime(zone, date.year, date.month, date.day);
    return HijriCalendar.fromDate(localDate).toFormat('dd MMMM yyyy');
  }

  PrayerViewModel(
    this._locationRepo,
    this._notificationService, {
    DateTime Function()? now,
    PrayerCalculationEngine calculationEngine =
        const AdhanPrayerCalculationEngine(),
    Future<PrayerCalculationPreferences> Function()? loadSettings,
    Future<void> Function(PrayerCalculationPreferences)? saveSettings,
  })  : _now = now ?? DateTime.now,
        _calculationEngine = calculationEngine,
        _loadSettings = loadSettings ??
            (() => PrayerCalculationSettingsRepository().load()),
        _saveCalculationSettings =
            saveSettings ?? PrayerCalculationSettingsRepository().saveVerified {
    WidgetsBinding.instance.addObserver(this);
    _startContextChecks();
    _initialization = _initialize();
    unawaited(_initialization);
  }

  late final Future<void> _initialization;
  bool _savedLocationMissing = false;
  LocationAccessIssue? _locationAccessIssue;

  /// Why the last foreground location lookup failed, when access was the cause.
  LocationAccessIssue? get locationAccessIssue => _locationAccessIssue;

  /// True after startup found no saved location and storage was readable.
  /// Zone and storage failures never start first-launch detection.
  Future<bool> savedLocationMissing() async {
    await _initialization;
    return !_isDisposed && _savedLocationMissing && _dayResult == null;
  }

  /// Resolves, validates, persists and schedules the current device location
  /// with no preview. Used for first-launch setup and the first-location retry.
  Future<void> detectCurrentLocation({bool requestPermission = true}) =>
      _fetchLocation(requestPermission: requestPermission);

  Future<void> _initialize() => _coordinate(_initializeNow);

  Future<void> _initializeNow() async {
    if (_isDisposed) return;
    LocationData? cachedLocation;
    try {
      cachedLocation = await _locationRepo.loadCachedLocation();
    } on PrayerLocationZoneFailure {
      if (_isDisposed) return;
      _storageReadFailed = false;
      _errorMessage =
          'تعذّر تحديد المنطقة الزمنية للموقع المحفوظ. اختر موقعًا يدويًا أو حدّد موقعك مجددًا.';
      _isLoading = false;
      notifyListeners();
      return;
    } catch (error, stack) {
      developer.log('Cached location read failed',
          error: error, stackTrace: stack);
      _publishStorageReadFailure();
      return;
    }
    if (_isDisposed) return;

    if (cachedLocation != null) {
      _city = cachedLocation.city;
      _countryCode = cachedLocation.countryCode;
      _region = cachedLocation.region;
      _zoneId = cachedLocation.zoneId;
      _usingManualLocation = cachedLocation.isManual;
      _isLoading = false;
      notifyListeners();

      await _calculateAndScheduleNow(
          cachedLocation.latitude, cachedLocation.longitude);

      if (!_usingManualLocation && !_storageReadFailed && _dayResult != null) {
        unawaited(_fetchLocation(isBackgroundCheck: true));
      }
    } else {
      // Check settings before acquiring a new location. A failed settings read
      // is not permission to start GPS recovery or persist a replacement.
      try {
        await _loadSettings();
      } catch (_) {
        _publishStorageReadFailure();
        return;
      }
      if (_isDisposed) return;
      _storageReadFailed = false;
      _savedLocationMissing = true;
      _errorMessage = 'اختر موقعًا لحساب مواقيت الصلاة.';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshNotifications() async {
    if (_dayResult != null) {
      await _calculateAndSchedule(
        _dayResult!.coordinates.latitude,
        _dayResult!.coordinates.longitude,
        propagateSyncError: true,
      );
    }
  }

  /// Shares lifecycle reconciliation with explicit permission recovery.
  Future<void> refreshAfterPermissionChange() =>
      _refresh('resume', _refreshOnResumeNow);

  Future<List<LocationData>> resolveManualLocationCandidates(
    String query,
  ) =>
      _locationRepo.resolveManualLocationCandidates(query);

  /// Resolves a current GPS candidate without applying or persisting it.
  Future<LocationData> resolveCurrentLocationCandidate() =>
      _locationRepo.resolveCurrentLocation(forceFresh: true);

  /// Prepares, commits, then publishes one explicitly selected candidate.
  Future<LocationApplicationResult> applyLocationCandidate(
    LocationData candidate,
  ) async =>
      _explicit(() => _applyLocationCandidate(candidate),
          LocationApplicationResult.rejected);

  Future<LocationImpactPreview> prepareLocationImpact(
    LocationData candidate,
  ) async {
    if (_isDisposed) {
      throw const LocationCandidateFailure('current_location_unavailable');
    }
    return _buildLocationImpactPreview(candidate);
  }

  Future<PrayerCalculationPreferences> loadCalculationPreferences() =>
      _loadSettings();

  Future<CalculationMethodImpactPreview> prepareCalculationMethodImpact(
    PrayerMethod? methodOverride,
  ) async {
    if (_isDisposed || _isApplyingLocation || _dayResult == null) {
      throw const CalculationMethodPreparationFailure(
        'calculation_context_unavailable',
      );
    }
    return _buildCalculationMethodPreview(methodOverride);
  }

  Future<CalculationMethodApplyResult> applyCalculationMethodImpact(
          CalculationMethodImpactPreview preview) =>
      _explicit(
          () => _applyCalculationMethodImpactNow(preview),
          const CalculationMethodApplyResult(
              CalculationMethodApplyStatus.rejected));

  Future<CalculationMethodApplyResult> _applyCalculationMethodImpactNow(
      CalculationMethodImpactPreview preview) async {
    if (_isDisposed || _isApplyingLocation) {
      return const CalculationMethodApplyResult(
        CalculationMethodApplyStatus.rejected,
      );
    }
    _isApplyingLocation = true;
    _errorMessage = '';
    notifyListeners();
    try {
      final latest = await _buildCalculationMethodPreview(
        preview.proposedPreferences.methodOverride,
      );
      if (_isDisposed) {
        return const CalculationMethodApplyResult(
          CalculationMethodApplyStatus.rejected,
        );
      }
      if (latest._fingerprint != preview._fingerprint) {
        return CalculationMethodApplyResult(
          CalculationMethodApplyStatus.reviewRequired,
          updatedPreview: latest,
        );
      }

      final activeDayBeforeCommit = _dayResult;
      final committedSequence = ++_calculationSequence;
      try {
        await _saveCalculationSettings(latest.proposedPreferences);
      } on CalculationSettingsPersistenceFailure catch (failure) {
        final status = switch (failure.code) {
          'preflight_read_failed' ||
          'write_not_verified' =>
            CalculationMethodApplyStatus.rejected,
          _ => CalculationMethodApplyStatus.persistenceIndeterminate,
        };
        return CalculationMethodApplyResult(status);
      } catch (error, stack) {
        developer.log(
          'Calculation method preference persistence is indeterminate',
          error: error,
          stackTrace: stack,
        );
        return const CalculationMethodApplyResult(
          CalculationMethodApplyStatus.persistenceIndeterminate,
        );
      }

      final contextStillMatches = !_isDisposed &&
          activeDayBeforeCommit != null &&
          identical(activeDayBeforeCommit, _dayResult) &&
          committedSequence == _calculationSequence &&
          _methodActiveContextFingerprint(
                activeDayBeforeCommit,
                _localCivilDate(activeDayBeforeCommit.zoneId, _now()),
              ) ==
              latest._activeContextFingerprint &&
          _localCivilDate(activeDayBeforeCommit.zoneId, _now()) ==
              latest.comparisonDate;
      if (!contextStillMatches) {
        try {
          await _saveCalculationSettings(latest.currentPreferences);
        } catch (error, stack) {
          developer.log(
            'Calculation method stale-context restoration is indeterminate',
            error: error,
            stackTrace: stack,
          );
          return const CalculationMethodApplyResult(
            CalculationMethodApplyStatus.persistenceIndeterminate,
          );
        }
        try {
          final refreshed = await _buildCalculationMethodPreview(
            preview.proposedPreferences.methodOverride,
          );
          return CalculationMethodApplyResult(
            CalculationMethodApplyStatus.reviewRequired,
            updatedPreview: refreshed,
          );
        } catch (error, stack) {
          developer.log(
            'Fresh calculation method review could not be prepared',
            error: error,
            stackTrace: stack,
          );
          return const CalculationMethodApplyResult(
            CalculationMethodApplyStatus.rejected,
          );
        }
      }

      final prepared = latest._prepared;
      _dayResult = prepared.day;
      _storageReadFailed = false;
      _timeline = prepared.timeline;
      _prayerTimes = prepared.day.completeDay;
      _calculatedDate = prepared.calculatedDate;
      _isLoading = false;
      _errorMessage = prepared.day.isComplete
          ? ''
          : 'بعض المواقيت غير متاحة فلكيًا لهذا اليوم.';
      _updateHijriDate();
      _startTimer();
      notifyListeners();

      final notificationsSynced = await _syncNotifications();
      if (_isDisposed) {
        return const CalculationMethodApplyResult(
            CalculationMethodApplyStatus.rejected);
      }
      if (!notificationsSynced) {
        _errorMessage =
            'تم تحديث طريقة الحساب، لكن تعذّر تحديث تذكيرات الصلاة.';
        notifyListeners();
        return CalculationMethodApplyResult(
          CalculationMethodApplyStatus.appliedWithNotificationWarning,
          methodOverride: latest.proposedPreferences.methodOverride,
        );
      }
      return CalculationMethodApplyResult(
        CalculationMethodApplyStatus.applied,
        methodOverride: latest.proposedPreferences.methodOverride,
      );
    } on PrayerCalculationFailure catch (error, stack) {
      developer.log(
        'Calculation method impact preparation failed',
        error: error,
        stackTrace: stack,
      );
      return const CalculationMethodApplyResult(
        CalculationMethodApplyStatus.rejected,
      );
    } on PrayerLocationZoneFailure catch (error, stack) {
      developer.log(
        'Calculation method timezone preparation failed',
        error: error,
        stackTrace: stack,
      );
      return const CalculationMethodApplyResult(
        CalculationMethodApplyStatus.rejected,
      );
    } on CalculationMethodPreparationFailure catch (error, stack) {
      if (error.code == 'context_changed' || error.code == 'date_changed') {
        try {
          final refreshed = await _buildCalculationMethodPreview(
            preview.proposedPreferences.methodOverride,
          );
          return CalculationMethodApplyResult(
            CalculationMethodApplyStatus.reviewRequired,
            updatedPreview: refreshed,
          );
        } catch (refreshError, refreshStack) {
          developer.log(
            'Fresh calculation method review could not be prepared',
            error: refreshError,
            stackTrace: refreshStack,
          );
        }
      }
      developer.log(
        'Calculation method context became unavailable',
        error: error,
        stackTrace: stack,
      );
      return const CalculationMethodApplyResult(
        CalculationMethodApplyStatus.rejected,
      );
    } catch (error, stack) {
      developer.log(
        'Calculation method application failed',
        error: error,
        stackTrace: stack,
      );
      return const CalculationMethodApplyResult(
        CalculationMethodApplyStatus.rejected,
      );
    } finally {
      _isApplyingLocation = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<CalculationMethodImpactPreview> _buildCalculationMethodPreview(
    PrayerMethod? methodOverride,
  ) async {
    final current = _dayResult;
    if (current == null || _zoneId == null) {
      throw const CalculationMethodPreparationFailure(
        'calculation_context_unavailable',
      );
    }
    final sequence = _calculationSequence;
    final now = _now();
    final comparisonDate = _localCivilDate(current.zoneId, now);
    final activeContextFingerprint =
        _methodActiveContextFingerprint(current, comparisonDate);
    final currentPreferences = await _loadSettings();
    if (_isDisposed ||
        !identical(current, _dayResult) ||
        sequence != _calculationSequence ||
        activeContextFingerprint !=
            _methodActiveContextFingerprint(
              current,
              _localCivilDate(current.zoneId, _now()),
            )) {
      throw const CalculationMethodPreparationFailure('context_changed');
    }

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
    final currentComparisonDay = _calculationEngine.calculatePartial(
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
      currentLocation: _city,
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
      engine: _calculationEngine,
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

  DateTime _localCivilDate(String zoneId, DateTime instant) {
    final zone = PrayerLocationZone.fromVerifiedId(zoneId);
    final local = tz.TZDateTime.from(instant, zone);
    return DateTime.utc(local.year, local.month, local.day);
  }

  String _methodActiveContextFingerprint(
    PrayerDayResult current,
    DateTime comparisonDate,
  ) =>
      [
        _city,
        _countryCode,
        _region,
        _zoneId,
        _usingManualLocation,
        _locationRequestSequence,
        current.coordinates.latitude,
        current.coordinates.longitude,
        current.coordinates.countryCode,
        current.zoneId,
        _calculationDayFingerprint(current),
        comparisonDate.toIso8601String(),
      ].join('|');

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

  String _calculationDayFingerprint(PrayerDayResult day) => [
        day.date.toIso8601String(),
        day.zoneId,
        day.coordinates.latitude,
        day.coordinates.longitude,
        day.coordinates.countryCode,
        day.profile.method.name,
        day.profile.asrSchool.name,
        day.profile.latitudeRule.name,
        day.profile.isAutomaticMethod,
        for (final event in PrayerEvent.values)
          '${event.name}:${day.timeFor(event)?.toUtc().microsecondsSinceEpoch ?? 'unavailable'}',
      ].join('|');

  Future<LocationImpactApplyResult> applyLocationImpact(
          LocationImpactPreview preview) =>
      _explicit(() => _applyLocationImpactNow(preview),
          const LocationImpactApplyResult(LocationImpactApplyStatus.rejected));

  Future<LocationImpactApplyResult> _applyLocationImpactNow(
      LocationImpactPreview preview) async {
    if (_isDisposed || _isApplyingLocation) {
      return const LocationImpactApplyResult(
        LocationImpactApplyStatus.rejected,
      );
    }
    _isApplyingLocation = true;
    final requestSequence = ++_locationRequestSequence;
    _errorMessage = '';
    notifyListeners();
    try {
      final latest = await _buildLocationImpactPreview(preview.candidate);
      if (_isDisposed || requestSequence != _locationRequestSequence) {
        return const LocationImpactApplyResult(
          LocationImpactApplyStatus.rejected,
        );
      }
      if (latest._fingerprint != preview._fingerprint) {
        return LocationImpactApplyResult(
          LocationImpactApplyStatus.reviewRequired,
          updatedPreview: latest,
        );
      }
      final applied = await _commitPreparedLocation(
        preview.candidate,
        latest._prepared,
        requestSequence,
      );
      return LocationImpactApplyResult(switch (applied) {
        LocationApplicationResult.applied => LocationImpactApplyStatus.applied,
        LocationApplicationResult.appliedWithNotificationWarning =>
          LocationImpactApplyStatus.appliedWithNotificationWarning,
        LocationApplicationResult.rejected =>
          LocationImpactApplyStatus.rejected,
      });
    } on PrayerLocationZoneFailure {
      _setLocationApplicationError('zone');
      return const LocationImpactApplyResult(
          LocationImpactApplyStatus.rejected);
    } on PrayerCalculationFailure {
      _setLocationApplicationError('calculation');
      return const LocationImpactApplyResult(
          LocationImpactApplyStatus.rejected);
    } on LocationPersistenceFailure {
      _setLocationApplicationError('persistence');
      return const LocationImpactApplyResult(
          LocationImpactApplyStatus.rejected);
    } on LocationCandidateFailure {
      _setLocationApplicationError('candidate');
      return const LocationImpactApplyResult(
          LocationImpactApplyStatus.rejected);
    } catch (error, stack) {
      developer.log('Location impact application failed',
          error: error, stackTrace: stack);
      _setLocationApplicationError('generic');
      return const LocationImpactApplyResult(
          LocationImpactApplyStatus.rejected);
    } finally {
      _isApplyingLocation = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<LocationApplicationResult> _applyLocationCandidate(
    LocationData candidate,
  ) async {
    if (_isDisposed || _isApplyingLocation) {
      return LocationApplicationResult.rejected;
    }
    _isApplyingLocation = true;
    final requestSequence = ++_locationRequestSequence;
    _errorMessage = '';
    notifyListeners();

    try {
      final prepared = await _prepareLocation(candidate);
      if (_isDisposed || requestSequence != _locationRequestSequence) {
        return LocationApplicationResult.rejected;
      }
      return await _commitPreparedLocation(
          candidate, prepared, requestSequence);
    } on PrayerLocationZoneFailure {
      if (!_isDisposed) {
        _errorMessage = 'منطقة الموقع الزمنية غير متاحة. اختر موقعًا آخر.';
        notifyListeners();
      }
      return LocationApplicationResult.rejected;
    } on PrayerCalculationFailure catch (error) {
      if (!_isDisposed) {
        _errorMessage = error.code == 'unresolved_solar_day'
            ? 'تعذّر حساب المواقيت فلكيًا في هذا التاريخ والموقع.'
            : 'تعذّر حساب مواقيت صحيحة لهذا الموقع.';
        notifyListeners();
      }
      return LocationApplicationResult.rejected;
    } on LocationPersistenceFailure {
      if (!_isDisposed) {
        _errorMessage = 'تعذّر حفظ الموقع. بقي الموقع السابق قيد الاستخدام.';
        notifyListeners();
      }
      return LocationApplicationResult.rejected;
    } on LocationCandidateFailure {
      if (!_isDisposed) {
        _errorMessage = 'بيانات الموقع غير صالحة. اختر نتيجة أخرى.';
        notifyListeners();
      }
      return LocationApplicationResult.rejected;
    } catch (error, stack) {
      developer.log('Location application preparation failed',
          error: error, stackTrace: stack);
      if (!_isDisposed) {
        _errorMessage =
            'تعذّر تطبيق هذا الموقع. بقي الموقع السابق قيد الاستخدام.';
        notifyListeners();
      }
      return LocationApplicationResult.rejected;
    } finally {
      _isApplyingLocation = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<LocationApplicationResult> _commitPreparedLocation(
    LocationData candidate,
    _PreparedLocation prepared,
    int requestSequence,
  ) async {
    await _locationRepo.persistAppliedLocation(candidate);
    // Persistence is the commit boundary. Publish the same candidate even if
    // a background location read began while the storage write was pending.
    if (_isDisposed) return LocationApplicationResult.rejected;
    final now = _now();
    final currentDate = _localCivilDate(candidate.zoneId, now);
    if (prepared.day.date != currentDate) {
      // The location is committed. Catch up a midnight crossed during storage
      // using the same verified inputs before publishing the new location.
      final timeline = PrayerEventTimeline.build(
        coordinates: prepared.day.coordinates,
        now: now,
        zoneId: candidate.zoneId,
        preferences: prepared.preferences,
        engine: _calculationEngine,
        futureDays: 1,
      );
      prepared = _PreparedLocation(
        timeline: timeline,
        day: timeline.days[currentDate]!,
        calculatedDate:
            DateTime(currentDate.year, currentDate.month, currentDate.day),
        preferences: prepared.preferences,
      );
    }
    _city = candidate.city;
    _countryCode = candidate.countryCode;
    _region = candidate.region;
    _zoneId = candidate.zoneId;
    _usingManualLocation = candidate.isManual;
    _dayResult = prepared.day;
    _storageReadFailed = false;
    _timeline = prepared.timeline;
    _prayerTimes = prepared.day.completeDay;
    _calculatedDate = prepared.calculatedDate;
    _isLoading = false;
    _updateHijriDate();
    _startTimer();
    notifyListeners();

    final notificationsSynced = await _syncNotifications();
    if (_isDisposed) return LocationApplicationResult.rejected;
    if (!notificationsSynced) {
      _errorMessage = 'تم تطبيق الموقع، لكن تعذّر تحديث تذكيرات الصلاة.';
      notifyListeners();
      return LocationApplicationResult.appliedWithNotificationWarning;
    }
    return LocationApplicationResult.applied;
  }

  void _setLocationApplicationError(String kind) {
    if (_isDisposed) return;
    _errorMessage = switch (kind) {
      'zone' => 'منطقة الموقع الزمنية غير متاحة. اختر موقعًا آخر.',
      'calculation' => 'تعذّر حساب مواقيت صحيحة لهذا الموقع.',
      'persistence' => 'تعذّر حفظ الموقع. بقي الموقع السابق قيد الاستخدام.',
      'candidate' => 'بيانات الموقع غير صالحة. اختر نتيجة أخرى.',
      _ => 'تعذّر تطبيق هذا الموقع. بقي الموقع السابق قيد الاستخدام.',
    };
    notifyListeners();
  }

  Future<LocationImpactPreview> _buildLocationImpactPreview(
    LocationData candidate,
  ) async {
    final prepared = await _prepareLocation(candidate);
    if (_isDisposed) {
      throw const LocationCandidateFailure('current_location_unavailable');
    }
    // Confirmation reads this context inside the existing operation queue.
    // A location established since the first preview requires a fresh review.
    final current = _dayResult;
    final currentLocation = currentLocationData;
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
    final currentComparisonDay = _calculationEngine.calculatePartial(
      coordinates: current.coordinates,
      date: comparisonDate,
      zoneId: current.zoneId,
      profile: current.profile,
    );
    final proposedComparisonDay = _calculationEngine.calculatePartial(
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
    String dayFingerprint(PrayerDayResult day) => [
          day.date.toIso8601String(),
          day.zoneId,
          day.coordinates.latitude,
          day.coordinates.longitude,
          day.profile.method.name,
          day.profile.asrSchool.name,
          day.profile.latitudeRule.name,
          day.profile.isAutomaticMethod,
          for (final event in PrayerEvent.values)
            '${event.name}:${day.timeFor(event)?.toUtc().microsecondsSinceEpoch ?? 'unavailable'}',
        ].join('|');
    final pref = prepared.preferences;
    return [
      _calculationSequence,
      comparisonDate.toIso8601String(),
      '$_city|$_countryCode|$_zoneId|$_region|$_usingManualLocation',
      '${candidate.latitude}|${candidate.longitude}|${candidate.city}|${candidate.region}|${candidate.countryCode}|${candidate.zoneId}|${candidate.isManual}',
      'preferences:${pref.methodOverride?.name}|${pref.asrSchool.name}|${pref.latitudeRuleOverride?.name}|${pref.minuteOffsets.entries.map((e) => '${e.key.name}=${e.value}').toList()}',
      'preparedDate:${prepared.day.date.toIso8601String()}',
      current == null ? 'first-location' : dayFingerprint(current),
      dayFingerprint(proposed),
    ].join('::');
  }

  Future<_PreparedLocation> _prepareLocation(LocationData candidate) async {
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
    final zone = PrayerLocationZone.fromVerifiedId(candidate.zoneId);
    final coordinates = PrayerCoordinates(
      candidate.latitude,
      candidate.longitude,
      countryCode: candidate.countryCode,
    );
    late PrayerCalculationPreferences preferences;
    try {
      preferences = await _loadSettings();
    } catch (_) {
      if (_isLoading) _publishStorageReadFailure();
      rethrow;
    }
    final now = _now();
    final localNow = tz.TZDateTime.from(now, zone);
    final timeline = PrayerEventTimeline.build(
      coordinates: coordinates,
      now: now,
      zoneId: zone.name,
      preferences: preferences,
      engine: _calculationEngine,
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

  Future<void> _fetchLocation(
          {bool isBackgroundCheck = false,
          bool refreshEvenIfUnchanged = false,
          bool? requestPermission}) =>
      _refresh('location', () async {
        if (isBackgroundCheck && _usingManualLocation) return;
        await _fetchLocationNow(
            isBackgroundCheck: isBackgroundCheck,
            refreshEvenIfUnchanged: refreshEvenIfUnchanged,
            requestPermission: requestPermission);
      });

  Future<void> _fetchLocationNow({
    bool isBackgroundCheck = false,
    bool refreshEvenIfUnchanged = false,
    bool? requestPermission,
  }) async {
    final requestSequence = ++_locationRequestSequence;
    if (!isBackgroundCheck) {
      _isLoading = true;
      _errorMessage = '';
      _locationAccessIssue = null;
      notifyListeners();
    }

    try {
      final location = await _locationRepo.resolveCurrentLocation(
        oldLat: _dayResult?.coordinates.latitude,
        oldLon: _dayResult?.coordinates.longitude,
        forceFresh: !isBackgroundCheck,
        requestPermission: requestPermission ?? !isBackgroundCheck,
      );
      if (_isDisposed || requestSequence != _locationRequestSequence) return;

      final locationChanged = _dayResult == null ||
          location.latitude != _dayResult!.coordinates.latitude ||
          location.longitude != _dayResult!.coordinates.longitude;
      final countryChanged = location.countryCode != _countryCode;
      final zoneChanged = location.zoneId != _zoneId;
      if (location.city != _city ||
          locationChanged ||
          countryChanged ||
          zoneChanged) {
        await _applyLocationCandidate(location);
        // A rejected candidate keeps its error message; never leave the
        // foreground lookup spinning.
        if (!isBackgroundCheck && _isLoading && !_isDisposed) {
          _isLoading = false;
          notifyListeners();
        }
      } else if (refreshEvenIfUnchanged) {
        await _calculateAndScheduleNow(location.latitude, location.longitude);
      } else if (!isBackgroundCheck) {
        _isLoading = false;
        notifyListeners();
      }
    } catch (e) {
      if (_isDisposed || requestSequence != _locationRequestSequence) return;
      if (e is PrayerLocationZoneFailure) {
        _errorMessage =
            'تعذّر تحديد المنطقة الزمنية للموقع الجديد. اختر موقعًا يدويًا؛ ستبقى مواقيت الموقع السابق حتى التصحيح.';
        _isLoading = false;
        notifyListeners();
      } else if (!isBackgroundCheck) {
        _locationAccessIssue =
            e is LocationAccessFailure ? e.issue : null;
        _errorMessage = switch (_locationAccessIssue) {
          LocationAccessIssue.permissionDenied =>
            'تم رفض الوصول إلى الموقع. يمكنك اختيار مدينة يدويًا أو المحاولة مرة أخرى.',
          LocationAccessIssue.permissionPermanentlyDenied =>
            'الوصول إلى الموقع محظور في إعدادات النظام. يمكنك اختيار مدينة يدويًا أو تغيير إذن التطبيق.',
          LocationAccessIssue.servicesDisabled =>
            'خدمات الموقع متوقفة. يمكنك اختيار مدينة يدويًا أو تشغيلها من الإعدادات.',
          null => 'تعذّر تحديد الموقع الحالي.',
        };
        _isLoading = false;
        notifyListeners();
      }
      if (refreshEvenIfUnchanged &&
          _dayResult != null &&
          e is! PrayerLocationZoneFailure) {
        await _calculateAndScheduleNow(
          _dayResult!.coordinates.latitude,
          _dayResult!.coordinates.longitude,
        );
      }
    }
  }

  Future<void> _calculateAndSchedule(double lat, double lon,
          {bool propagateSyncError = false}) =>
      _refresh(propagateSyncError ? 'settingsRefresh' : 'date', () async {
        final active = _dayResult;
        if (!propagateSyncError &&
            active != null &&
            _isSameDate(active.date, _localCivilDate(active.zoneId, _now()))) {
          return;
        }
        await _calculateAndScheduleNow(active?.coordinates.latitude ?? lat,
            active?.coordinates.longitude ?? lon,
            propagateSyncError: propagateSyncError);
      });

  Future<void> _calculateAndScheduleNow(
    double lat,
    double lon, {
    bool propagateSyncError = false,
  }) async {
    if (_isDisposed || _isApplyingLocation) return;
    final calculationSequence = ++_calculationSequence;
    late DateTime now;
    late tz.Location zone;
    late tz.TZDateTime localNow;
    final coordinates = PrayerCoordinates(lat, lon, countryCode: _countryCode);
    PrayerEventTimeline timeline;
    PrayerDayResult day;
    try {
      zone = PrayerLocationZone.fromVerifiedId(_zoneId);
      late PrayerCalculationPreferences preferences;
      try {
        preferences = await _loadSettings();
      } catch (_) {
        _publishStorageReadFailure();
        if (propagateSyncError) rethrow;
        return;
      }
      if (_isDisposed) return;
      _storageReadFailed = false;
      now = _now();
      localNow = tz.TZDateTime.from(now, zone);
      timeline = PrayerEventTimeline.build(
        coordinates: coordinates,
        now: now,
        zoneId: zone.name,
        preferences: preferences,
        engine: _calculationEngine,
        futureDays: 1,
      );
      day = timeline
          .days[DateTime.utc(localNow.year, localNow.month, localNow.day)]!;
    } on PrayerLocationZoneFailure {
      if (_isDisposed ||
          _isApplyingLocation ||
          calculationSequence != _calculationSequence) {
        return;
      }
      _errorMessage = 'منطقة الموقع الزمنية غير متاحة. اختر الموقع مجددًا.';
      _prayerTimes = null;
      _dayResult = null;
      _timeline = null;
      _nextPrayer = null;
      _nextPrayerDate = null;
      _isLoading = false;
      notifyListeners();
      if (propagateSyncError) rethrow;
      return;
    } on PrayerCalculationFailure catch (error) {
      if (_isDisposed || calculationSequence != _calculationSequence) return;
      _errorMessage = error.code == 'unresolved_solar_day'
          ? 'تعذّر حساب المواقيت فلكيًا في هذا التاريخ والموقع.'
          : 'تعذّر حساب مواقيت صحيحة لهذا الموقع.';
      _prayerTimes = null;
      _dayResult = null;
      _timeline = null;
      _nextPrayer = null;
      _nextPrayerDate = null;
      _isLoading = false;
      notifyListeners();
      if (propagateSyncError) rethrow;
      return;
    } catch (error, stack) {
      if (_storageReadFailed) {
        if (propagateSyncError) rethrow;
        return;
      }
      developer.log('Prayer calculation failed unexpectedly',
          error: error, stackTrace: stack);
      if (_isDisposed || calculationSequence != _calculationSequence) return;
      _errorMessage = 'تعذّر إكمال حساب المواقيت لهذا الموقع.';
      _prayerTimes = null;
      _dayResult = null;
      _timeline = null;
      _nextPrayer = null;
      _nextPrayerDate = null;
      _isLoading = false;
      notifyListeners();
      if (propagateSyncError) rethrow;
      return;
    }
    if (_isDisposed ||
        _isApplyingLocation ||
        calculationSequence != _calculationSequence) {
      return;
    }
    _errorMessage =
        day.isComplete ? '' : 'بعض المواقيت غير متاحة فلكيًا لهذا اليوم.';
    _storageReadFailed = false;
    _isLoading = false;
    _dayResult = day;
    _timeline = timeline;
    _prayerTimes = day.completeDay;
    _calculatedDate = DateTime(localNow.year, localNow.month, localNow.day);
    _updateHijriDate();
    notifyListeners();

    _startTimer();
    if (_isApplyingLocation || calculationSequence != _calculationSequence) {
      return;
    }
    await _syncNotifications(propagateError: propagateSyncError);
  }

  Future<bool> _syncNotifications({bool propagateError = false}) async {
    if (_isDisposed || _dayResult == null) return false;
    if (_storageReadFailed) {
      if (propagateError) {
        throw StateError('Settings require an authoritative read');
      }
      return false;
    }
    _lastSyncAttempt = _now();
    try {
      await _notificationService.scheduleAllNotifications(
        _dayResult!.coordinates,
      );
      if (_isDisposed) return false;
      _needsNotificationSync = false;
      return true;
    } catch (error) {
      if (_isDisposed) return false;
      _needsNotificationSync = error is! PrayerCalculationFailure &&
          error is! PrayerLocationZoneFailure;
      developer.log('Prayer notification sync failed: $error');
      if (propagateError) rethrow;
      return false;
    }
  }

  bool _isSameDate(DateTime? first, DateTime second) =>
      first != null &&
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startContextChecks();
      unawaited(_refreshOnResume());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _contextTimer?.cancel();
    }
  }

  void _startContextChecks() {
    _contextTimer?.cancel();
    _contextTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      // Android reads device location only on launch, resume or user action;
      // periodic ticks recalculate from the saved location.
      unawaited(_refresh(
          'resume',
          () => _refreshOnResumeNow(
              readDeviceLocation:
                  defaultTargetPlatform != TargetPlatform.android)));
    });
  }

  Future<void> _refreshOnResume() => _refresh('resume', _refreshOnResumeNow);

  Future<void> _refreshOnResumeNow({bool readDeviceLocation = true}) async {
    if (_isResuming || _storageReadFailed) return;
    _isResuming = true;
    try {
      try {
        await LocalTimezone.refresh();
      } catch (error) {
        developer.log('Timezone refresh failed: $error');
      }
      if (_isDisposed) return;
      if ((_usingManualLocation || !readDeviceLocation) && _dayResult != null) {
        await _calculateAndScheduleNow(
          _dayResult!.coordinates.latitude,
          _dayResult!.coordinates.longitude,
        );
      }
      if (!_usingManualLocation && readDeviceLocation && _dayResult != null) {
        await _fetchLocationNow(
          isBackgroundCheck: true,
          refreshEvenIfUnchanged: true,
        );
      }
    } finally {
      _isResuming = false;
    }
  }

  void _startTimer() {
    _timer?.cancel();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateCountdown();
    });

    _updateCountdown();
  }

  void _updateCountdown() {
    if (_dayResult == null || _timeline == null || _storageReadFailed) return;

    final now = _now();
    final zone = tz.getLocation(_dayResult!.zoneId);
    final localNow = tz.TZDateTime.from(now, zone);
    if (!_isSameDate(_calculatedDate, localNow)) {
      if (!_isRefreshingDate) {
        _isRefreshingDate = true;
        unawaited(_calculateAndSchedule(
          _dayResult!.coordinates.latitude,
          _dayResult!.coordinates.longitude,
        ).whenComplete(() => _isRefreshingDate = false));
      }
      return;
    }
    if (_needsNotificationSync &&
        (_lastSyncAttempt == null ||
            now.difference(_lastSyncAttempt!) >= const Duration(minutes: 5))) {
      unawaited(_refresh('notificationRetry', () async {
        if (_needsNotificationSync) await _syncNotifications();
      }));
    }
    final next = _timeline!.nextAfter(now);
    _nextPrayer = next?.event;
    _nextPrayerDate = next?.prayerDate;
    final previousDate = next != null &&
        next.prayerDate.isBefore(
            DateTime.utc(localNow.year, localNow.month, localNow.day));
    _nextPrayerName = next == null
        ? 'لا وقت متاح'
        : previousDate
            ? '${_getPrayerName(next.event)} (من أمس)'
            : _getPrayerName(next.event);
    _timeUntilNextPrayer =
        next == null ? Duration.zero : next.when.difference(now);

    notifyListeners();
  }

  void _updateHijriDate() {
    if (_dayResult == null) return;
    final zone = tz.getLocation(_dayResult!.zoneId);
    final hijri = HijriCalendar.fromDate(tz.TZDateTime.from(_now(), zone));
    _hijriDate = hijri.toFormat("dd MMMM yyyy");
    notifyListeners();
  }

  String _getPrayerName(PrayerEvent prayer) {
    switch (prayer) {
      case PrayerEvent.fajr:
        return 'الفجر';
      case PrayerEvent.sunrise:
        return 'الشروق';
      case PrayerEvent.dhuhr:
        return 'الظهر';
      case PrayerEvent.asr:
        return 'العصر';
      case PrayerEvent.maghrib:
        return 'المغرب';
      case PrayerEvent.isha:
        return 'العشاء';
    }
  }

  String formatDuration(Duration duration) {
    if (duration.isNegative) return '00:00:00';
    String two(int n) => n.toString().padLeft(2, '0');
    return "${two(duration.inHours)}:${two(duration.inMinutes % 60)}:${two(duration.inSeconds % 60)}";
  }

  String formatTime(DateTime? time) {
    if (time == null || _dayResult == null) return '--:--';
    final zone = tz.getLocation(_dayResult!.zoneId);
    return DateFormat.Hm().format(tz.TZDateTime.from(time, zone));
  }

  PrayerEvent? _getCurrentPrayer() {
    return _timeline?.currentAt(_now())?.event;
  }

  Gradient getDynamicGradient() {
    Color start;
    final end = const Color(0xFF121212);
    final current = _getCurrentPrayer();

    switch (current) {
      case PrayerEvent.fajr:
        start = const Color(0xFF1a237e);
        break;
      case PrayerEvent.sunrise:
        start = const Color(0xFF4a148c);
        break;
      case PrayerEvent.dhuhr:
        start = const Color(0xFF01579b);
        break;
      case PrayerEvent.asr:
        start = const Color(0xFFe65100);
        break;
      case PrayerEvent.maghrib:
        start = const Color(0xFFb71c1c);
        break;
      case PrayerEvent.isha:
      case null:
        start = const Color(0xFF000000);
        break;
    }

    return LinearGradient(
      colors: [start.withValues(alpha: 0.5), end],
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      stops: const [0.0, 0.7],
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _contextTimer?.cancel();
    super.dispose();
  }
}
