import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/data/services/local_timezone.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_event_timeline.dart';
import 'package:prayer_times_app/data/services/prayer_location_zone.dart';
import 'package:timezone/timezone.dart' as tz;

import 'prayer_display.dart';
import 'prayer_operation_queue.dart';

part 'prayer_impact.dart';

final prayerViewModelProvider = ChangeNotifierProvider<PrayerViewModel>((ref) {
  final locationRepo = ref.watch(locationRepositoryProvider);
  final notificationService = ref.watch(notificationServiceProvider);
  return PrayerViewModel(locationRepo, notificationService);
});

/// Snapshot the values used outside the live countdown. Selecting the mutable
/// notifier alone would miss changes to its fields.
final homePrayerSelection = prayerViewModelProvider.select((vm) => (
      model: vm,
      loading: vm.isLoading,
      storageFailure: vm.storageReadFailed,
      error: vm.errorMessage,
      access: vm.locationAccessIssue,
      city: vm.city,
      day: vm.dayResult,
      hijri: vm.hijriDate,
      next: vm.nextPrayer,
      nextDate: vm._nextPrayerDate,
      current: vm._getCurrentPrayer(),
    ));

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
  final _operations = PrayerOperationQueue();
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

  Future<void> retryStorageRead() =>
      _operations.refresh(PrayerRefresh.storageRecovery, () async {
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

  Future<void> runSettingsUpdate(Future<void> Function() persist,
          {bool notificationsOnly = false}) =>
      _operations.run(() async {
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
        if (notificationsOnly) {
          await _syncNotifications(propagateError: true);
        } else {
          await _synchronizeSettingsNow();
        }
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
    return PrayerDisplay.hijriDate(localDate);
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

  Future<void> _initialize() => _operations.run(_initializeNow);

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
      _operations.refresh(PrayerRefresh.resume, _refreshOnResumeNow);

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
      _operations.submit(() => _applyLocationCandidate(candidate),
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
      _operations.submit(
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

    return _impactBuilder.method(
      methodOverride: methodOverride,
      current: current,
      currentPreferences: currentPreferences,
      now: now,
      comparisonDate: comparisonDate,
      activeContextFingerprint: activeContextFingerprint,
    );
  }

  _PrayerImpactBuilder get _impactBuilder => _PrayerImpactBuilder(
        engine: _calculationEngine,
        city: _city,
        sequence: _calculationSequence,
        locationFingerprint:
            '$_city|$_countryCode|$_zoneId|$_region|$_usingManualLocation',
      );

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
        _PrayerImpactBuilder._calculationDayFingerprint(current),
        comparisonDate.toIso8601String(),
      ].join('|');

  Future<LocationImpactApplyResult> applyLocationImpact(
          LocationImpactPreview preview) =>
      _operations.submit(() => _applyLocationImpactNow(preview),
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
    return _impactBuilder.location(
      candidate: candidate,
      prepared: prepared,
      current: _dayResult,
      currentLocation: currentLocationData,
    );
  }

  Future<_PreparedLocation> _prepareLocation(LocationData candidate) async {
    final zone = _PrayerImpactBuilder.validateLocation(candidate);
    late PrayerCalculationPreferences preferences;
    try {
      preferences = await _loadSettings();
    } catch (_) {
      if (_isLoading) _publishStorageReadFailure();
      rethrow;
    }
    return _PrayerImpactBuilder.prepareLocation(
      candidate: candidate,
      zone: zone,
      preferences: preferences,
      now: _now(),
      engine: _calculationEngine,
    );
  }

  Future<void> _fetchLocation(
          {bool isBackgroundCheck = false,
          bool refreshEvenIfUnchanged = false,
          bool? requestPermission}) =>
      _operations.refresh(PrayerRefresh.location, () async {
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
        _locationAccessIssue = e is LocationAccessFailure ? e.issue : null;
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
      _operations.refresh(
          propagateSyncError
              ? PrayerRefresh.settingsRefresh
              : PrayerRefresh.date, () async {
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
      unawaited(_operations.refresh(
          PrayerRefresh.resume,
          () => _refreshOnResumeNow(
              readDeviceLocation:
                  defaultTargetPlatform != TargetPlatform.android)));
    });
  }

  Future<void> _refreshOnResume() =>
      _operations.refresh(PrayerRefresh.resume, _refreshOnResumeNow);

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
      unawaited(_operations.refresh(PrayerRefresh.notificationRetry, () async {
        if (_needsNotificationSync) await _syncNotifications();
      }));
    }
    final next = _timeline!.nextAfter(now);
    _nextPrayer = next?.event;
    _nextPrayerDate = next?.prayerDate;
    final previousDate = next != null &&
        next.prayerDate.isBefore(
            DateTime.utc(localNow.year, localNow.month, localNow.day));
    _nextPrayerName =
        PrayerDisplay.nextName(next?.event, previousDate: previousDate);
    _timeUntilNextPrayer =
        next == null ? Duration.zero : next.when.difference(now);

    notifyListeners();
  }

  void _updateHijriDate() {
    if (_dayResult == null) return;
    final zone = tz.getLocation(_dayResult!.zoneId);
    _hijriDate = PrayerDisplay.hijriDate(tz.TZDateTime.from(_now(), zone));
    notifyListeners();
  }

  String formatDuration(Duration duration) =>
      PrayerDisplay.formatDuration(duration);

  String formatTime(DateTime? time) =>
      PrayerDisplay.formatTime(time, _dayResult?.zoneId);

  PrayerEvent? _getCurrentPrayer() {
    return _timeline?.currentAt(_now())?.event;
  }

  Gradient getDynamicGradient() => PrayerDisplay.gradient(_getCurrentPrayer());

  @override
  void dispose() {
    _isDisposed = true;
    _operations.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _contextTimer?.cancel();
    super.dispose();
  }
}
