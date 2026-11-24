import 'dart:async';
import 'dart:developer' as developer;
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

class _PreparedLocation {
  const _PreparedLocation({
    required this.timeline,
    required this.day,
    required this.calculatedDate,
  });

  final PrayerEventTimeline timeline;
  final PrayerDayResult day;
  final DateTime calculatedDate;
}

class PrayerViewModel extends ChangeNotifier with WidgetsBindingObserver {
  final LocationRepository _locationRepo;
  final PrayerNotificationScheduler _notificationService;
  final PrayerCalculationEngine _calculationEngine;
  final Future<PrayerCalculationPreferences> Function() _loadSettings;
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
  int _locationRequestSequence = 0;
  int _calculationSequence = 0;

  bool _isLoading = true;
  String _city = '... جاري تحديد الموقع';
  String? _countryCode;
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
  })  : _now = now ?? DateTime.now,
        _calculationEngine = calculationEngine,
        _loadSettings = loadSettings ??
            (() => PrayerCalculationSettingsRepository().load()) {
    WidgetsBinding.instance.addObserver(this);
    _startContextChecks();
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    Future.delayed(Duration.zero, () async {
      try {
        final granted = await _notificationService.requestPermissions();
        if (granted && !_isDisposed && _dayResult != null) {
          await refreshNotifications();
        }
      } catch (error) {
        developer.log('Notification permission refresh failed: $error');
      }
    });

    LocationData? cachedLocation;
    try {
      cachedLocation = await _locationRepo.loadCachedLocation();
    } on PrayerLocationZoneFailure {
      if (_isDisposed) return;
      _errorMessage =
          'تعذّر تحديد المنطقة الزمنية للموقع المحفوظ. اختر موقعًا يدويًا أو حدّد موقعك مجددًا.';
      _isLoading = false;
      notifyListeners();
      return;
    }
    if (_isDisposed) return;

    if (cachedLocation != null) {
      _city = cachedLocation.city;
      _countryCode = cachedLocation.countryCode;
      _zoneId = cachedLocation.zoneId;
      _usingManualLocation = cachedLocation.isManual;
      _isLoading = false;
      notifyListeners();

      await _calculateAndSchedule(
          cachedLocation.latitude, cachedLocation.longitude);

      if (!_usingManualLocation) {
        unawaited(_fetchLocation(isBackgroundCheck: true));
      }
    } else {
      _isLoading = true;
      notifyListeners();
      await _fetchLocation();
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
      await _locationRepo.persistAppliedLocation(candidate);
      // Persistence is the commit boundary. Once it succeeds, publish that
      // exact candidate even if a background read began while it was pending.
      if (_isDisposed) return LocationApplicationResult.rejected;

      _city = candidate.city;
      _countryCode = candidate.countryCode;
      _zoneId = candidate.zoneId;
      _usingManualLocation = candidate.isManual;
      _dayResult = prepared.day;
      _timeline = prepared.timeline;
      _prayerTimes = prepared.day.completeDay;
      _calculatedDate = prepared.calculatedDate;
      _isLoading = false;
      _updateHijriDate();
      _startTimer();
      notifyListeners();

      final notificationsSynced = await _syncNotifications();
      if (!notificationsSynced) {
        _errorMessage = 'تم تطبيق الموقع، لكن تعذّر تحديث تذكيرات الصلاة.';
        notifyListeners();
        return LocationApplicationResult.appliedWithNotificationWarning;
      }
      return LocationApplicationResult.applied;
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
    final now = _now();
    final localNow = tz.TZDateTime.from(now, zone);
    final coordinates = PrayerCoordinates(
      candidate.latitude,
      candidate.longitude,
      countryCode: candidate.countryCode,
    );
    final preferences = await _loadSettings();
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
    );
  }

  Future<void> _fetchLocation({
    bool isBackgroundCheck = false,
    bool refreshEvenIfUnchanged = false,
  }) async {
    final requestSequence = ++_locationRequestSequence;
    if (!isBackgroundCheck) {
      _isLoading = true;
      _errorMessage = '';
      notifyListeners();
    }

    try {
      final location = await _locationRepo.resolveCurrentLocation(
        oldLat: _dayResult?.coordinates.latitude,
        oldLon: _dayResult?.coordinates.longitude,
        forceFresh: !isBackgroundCheck,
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
        await applyLocationCandidate(location);
      } else if (refreshEvenIfUnchanged) {
        await _calculateAndSchedule(location.latitude, location.longitude);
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
        _errorMessage = 'تعذّر تحديد الموقع الحالي.';
        _isLoading = false;
        notifyListeners();
      }
      if (refreshEvenIfUnchanged &&
          _dayResult != null &&
          e is! PrayerLocationZoneFailure) {
        await _calculateAndSchedule(
          _dayResult!.coordinates.latitude,
          _dayResult!.coordinates.longitude,
        );
      }
    }
  }

  Future<void> _calculateAndSchedule(
    double lat,
    double lon, {
    bool propagateSyncError = false,
  }) async {
    final calculationSequence = ++_calculationSequence;
    final now = _now();
    late tz.Location zone;
    late tz.TZDateTime localNow;
    final coordinates = PrayerCoordinates(lat, lon, countryCode: _countryCode);
    PrayerEventTimeline timeline;
    PrayerDayResult day;
    try {
      zone = PrayerLocationZone.fromVerifiedId(_zoneId);
      localNow = tz.TZDateTime.from(now, zone);
      final preferences = await _loadSettings();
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
      if (_isDisposed || calculationSequence != _calculationSequence) return;
      _errorMessage = 'منطقة الموقع الزمنية غير متاحة. اختر الموقع مجددًا.';
      _prayerTimes = null;
      _dayResult = null;
      _timeline = null;
      _nextPrayer = null;
      _nextPrayerDate = null;
      _isLoading = false;
      notifyListeners();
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
      return;
    } catch (error, stack) {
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
      return;
    }
    if (_isDisposed || calculationSequence != _calculationSequence) return;
    _errorMessage =
        day.isComplete ? '' : 'بعض المواقيت غير متاحة فلكيًا لهذا اليوم.';
    _isLoading = false;
    _dayResult = day;
    _timeline = timeline;
    _prayerTimes = day.completeDay;
    _calculatedDate = DateTime(localNow.year, localNow.month, localNow.day);
    _updateHijriDate();
    notifyListeners();

    _startTimer();
    await _syncNotifications(propagateError: propagateSyncError);
  }

  Future<bool> _syncNotifications({bool propagateError = false}) async {
    if (_dayResult == null) return false;
    _lastSyncAttempt = _now();
    try {
      await _notificationService.scheduleAllNotifications(
        _dayResult!.coordinates,
      );
      _needsNotificationSync = false;
      return true;
    } catch (error) {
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
      unawaited(_refreshOnResume());
    });
  }

  Future<void> _refreshOnResume() async {
    if (_isResuming) return;
    _isResuming = true;
    try {
      try {
        await LocalTimezone.refresh();
      } catch (error) {
        developer.log('Timezone refresh failed: $error');
      }
      if (_isDisposed) return;
      if (_dayResult != null) {
        await _calculateAndSchedule(
          _dayResult!.coordinates.latitude,
          _dayResult!.coordinates.longitude,
        );
      }
      if (!_usingManualLocation) {
        await _fetchLocation(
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
    if (_dayResult == null || _timeline == null) return;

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
      unawaited(_syncNotifications());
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
      colors: [start.withOpacity(0.5), end],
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
