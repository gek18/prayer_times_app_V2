import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

const _initialLocation = LocationData(
  latitude: 41.0082,
  longitude: 28.9784,
  city: 'İstanbul',
  zoneId: 'Europe/Istanbul',
  countryCode: 'TR',
  isManual: true,
);

const _kiruna = LocationData(
  latitude: 67.8558,
  longitude: 20.2253,
  city: 'Kiruna',
  region: 'Norrbotten County',
  zoneId: 'Europe/Stockholm',
  countryCode: 'SE',
  isManual: true,
);

const _paris = LocationData(
  latitude: 48.8566,
  longitude: 2.3522,
  city: 'Paris',
  region: 'Île-de-France',
  zoneId: 'Europe/Paris',
  countryCode: 'FR',
  isManual: true,
);

class _LocationRepository extends LocationRepository {
  bool failPersistence = false;
  int persistenceCalls = 0;

  @override
  Future<LocationData?> loadCachedLocation() async => _initialLocation;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async =>
      _initialLocation;

  @override
  Future<List<LocationData>> resolveManualLocationCandidates(
          String query) async =>
      [_kiruna];

  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {
    persistenceCalls++;
    if (failPersistence) {
      throw const LocationPersistenceFailure('injected_write_failure');
    }
    await super.persistAppliedLocation(candidate);
  }
}

class _ToggleCalculationEngine implements PrayerCalculationEngine {
  final delegate = const AdhanPrayerCalculationEngine();
  bool fail = false;

  void _maybeFail() {
    if (fail) throw const PrayerCalculationFailure('injected_calculation');
  }

  @override
  PrayerDay calculate({
    required PrayerCoordinates coordinates,
    required DateTime date,
    required String zoneId,
    required PrayerCalculationProfile profile,
  }) {
    _maybeFail();
    return delegate.calculate(
      coordinates: coordinates,
      date: date,
      zoneId: zoneId,
      profile: profile,
    );
  }

  @override
  PrayerDayResult calculatePartial({
    required PrayerCoordinates coordinates,
    required DateTime date,
    required String zoneId,
    required PrayerCalculationProfile profile,
  }) {
    _maybeFail();
    return delegate.calculatePartial(
      coordinates: coordinates,
      date: date,
      zoneId: zoneId,
      profile: profile,
    );
  }
}

class _Notifications implements PrayerNotificationScheduler {
  int scheduleCalls = 0;
  bool fail = false;
  PrayerCoordinates? lastCoordinates;
  String? persistedCityAtSchedule;

  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    scheduleCalls++;
    lastCoordinates = coordinates;
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString('applied_location_snapshot_v1');
    if (raw != null) {
      persistedCityAtSchedule =
          (jsonDecode(raw) as Map<String, dynamic>)['city'] as String?;
    }
    if (fail) throw StateError('Injected notification refresh failure');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    timezone_data.initializeTimeZones();
  });

  setUp(() {
    timezone.setLocalLocation(timezone.getLocation('Europe/Istanbul'));
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': jsonEncode({
        'latitude': _initialLocation.latitude,
        'longitude': _initialLocation.longitude,
        'city': _initialLocation.city,
        'countryCode': _initialLocation.countryCode,
        'zoneId': _initialLocation.zoneId,
        'isManual': true,
      }),
      'prayer_calculation_preferences_v1': jsonEncode({
        'methodOverride': PrayerMethod.karachi.name,
        'asrSchool': AsrSchool.hanafi.name,
        'latitudeRuleOverride': LatitudeRule.seventhOfNight.name,
        'minuteOffsets': {'fajr': 3},
      }),
      'unrelated-setting': 'preserve',
    });
  });

  testWidgets('candidate resolution is read-only and partial days apply safely',
      (tester) async {
    final repository = _LocationRepository();
    final notifications = _Notifications();
    final viewModel = PrayerViewModel(
      repository,
      notifications,
      now: () => DateTime.utc(2025, 6, 20, 10),
    );
    await _waitForDay(tester, viewModel);
    final originalDay = viewModel.dayResult!;
    final originalPreferences = await _preferenceSnapshot();
    final schedulesBefore = notifications.scheduleCalls;

    final candidates =
        await viewModel.resolveManualLocationCandidates('Kiruna, Sweden');

    expect(candidates, [_kiruna]);
    expect(await _preferenceSnapshot(), originalPreferences);
    expect(identical(viewModel.dayResult, originalDay), isTrue);
    expect(viewModel.city, 'İstanbul');
    expect(notifications.scheduleCalls, schedulesBefore);

    final result = await viewModel.applyLocationCandidate(candidates.single);
    final preferences = await SharedPreferences.getInstance();
    final applied = jsonDecode(
      preferences.getString('applied_location_snapshot_v1')!,
    ) as Map<String, dynamic>;

    expect(result, LocationApplicationResult.applied);
    expect(applied['city'], 'Kiruna');
    expect(applied['zoneId'], 'Europe/Stockholm');
    expect(viewModel.city, 'Kiruna');
    expect(viewModel.isManualLocation, isTrue);
    expect(viewModel.dayResult!.coordinates.latitude, _kiruna.latitude);
    expect(viewModel.dayResult!.coordinates.longitude, _kiruna.longitude);
    expect(viewModel.dayResult!.zoneId, _kiruna.zoneId);
    expect(viewModel.dayResult!.profile.method, PrayerMethod.karachi);
    expect(viewModel.dayResult!.profile.asrSchool, AsrSchool.hanafi);
    expect(viewModel.nextPrayerTime, isNotNull);
    expect(viewModel.timeUntilNextPrayer, isNot(Duration.zero));
    expect(notifications.scheduleCalls, schedulesBefore + 1);
    expect(notifications.lastCoordinates?.latitude, _kiruna.latitude);
    expect(notifications.persistedCityAtSchedule, 'Kiruna');
    expect(originalDay.zoneId, 'Europe/Istanbul');
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('calculation failure leaves all applied state and storage intact',
      (tester) async {
    final repository = _LocationRepository();
    final notifications = _Notifications();
    final engine = _ToggleCalculationEngine();
    final viewModel = PrayerViewModel(
      repository,
      notifications,
      now: () => DateTime.utc(2025, 6, 20, 10),
      calculationEngine: engine,
    );
    await _waitForDay(tester, viewModel);
    final before = _observableSnapshot(viewModel);
    final preferencesBefore = await _preferenceSnapshot();
    final schedulesBefore = notifications.scheduleCalls;
    engine.fail = true;

    final result = await viewModel.applyLocationCandidate(_kiruna);

    expect(result, LocationApplicationResult.rejected);
    _expectSameObservableSnapshot(viewModel, before);
    expect(await _preferenceSnapshot(), preferencesBefore);
    expect(repository.persistenceCalls, 0);
    expect(notifications.scheduleCalls, schedulesBefore);
    expect(viewModel.errorMessage, contains('حساب'));
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('persistence failure does not publish or schedule candidate',
      (tester) async {
    final repository = _LocationRepository()..failPersistence = true;
    final notifications = _Notifications();
    final viewModel = PrayerViewModel(
      repository,
      notifications,
      now: () => DateTime.utc(2025, 6, 20, 10),
    );
    await _waitForDay(tester, viewModel);
    final before = _observableSnapshot(viewModel);
    final preferencesBefore = await _preferenceSnapshot();
    final schedulesBefore = notifications.scheduleCalls;

    final result = await viewModel.applyLocationCandidate(_kiruna);

    expect(result, LocationApplicationResult.rejected);
    _expectSameObservableSnapshot(viewModel, before);
    expect(await _preferenceSnapshot(), preferencesBefore);
    expect(repository.persistenceCalls, 1);
    expect(notifications.scheduleCalls, schedulesBefore);
    expect(viewModel.errorMessage, contains('حفظ'));
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('notification failure keeps applied data coherent and warns',
      (tester) async {
    final repository = _LocationRepository();
    final notifications = _Notifications();
    final viewModel = PrayerViewModel(
      repository,
      notifications,
      now: () => DateTime.utc(2025, 6, 20, 10),
    );
    await _waitForDay(tester, viewModel);
    notifications.fail = true;

    final result = await viewModel.applyLocationCandidate(_kiruna);

    expect(result, LocationApplicationResult.appliedWithNotificationWarning);
    expect(viewModel.city, 'Kiruna');
    expect(viewModel.dayResult!.coordinates.latitude, _kiruna.latitude);
    expect(viewModel.dayResult!.zoneId, _kiruna.zoneId);
    expect(viewModel.notificationSyncPending, isTrue);
    expect(viewModel.errorMessage, contains('تذكيرات'));
    expect(notifications.lastCoordinates?.latitude, _kiruna.latitude);
    expect(notifications.persistedCityAtSchedule, 'Kiruna');
    expect(
      (await SharedPreferences.getInstance())
          .getString('applied_location_snapshot_v1'),
      isNotNull,
    );
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('automatic method policy follows the selected country',
      (tester) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      PrayerCalculationSettingsRepository.key,
      jsonEncode({'asrSchool': AsrSchool.standard.name}),
    );
    final repository = _LocationRepository();
    final notifications = _Notifications();
    final viewModel = PrayerViewModel(
      repository,
      notifications,
      now: () => DateTime.utc(2025, 6, 20, 10),
    );
    await _waitForDay(tester, viewModel);

    final result = await viewModel.applyLocationCandidate(_paris);

    expect(result, LocationApplicationResult.applied);
    expect(viewModel.dayResult!.profile.method, PrayerMethod.muslimWorldLeague);
    expect(viewModel.dayResult!.profile.isAutomaticMethod, isTrue);
    expect(viewModel.dayResult!.coordinates.countryCode, 'FR');
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('invalid candidate is rejected before persistence',
      (tester) async {
    final repository = _LocationRepository();
    final notifications = _Notifications();
    final viewModel = PrayerViewModel(repository, notifications);
    await _waitForDay(tester, viewModel);
    final before = viewModel.dayResult;

    final result = await viewModel.applyLocationCandidate(
      const LocationData(
        latitude: 41.0082,
        longitude: 28.9784,
        city: 'Istanbul',
        zoneId: 'Europe/London',
        isManual: true,
      ),
    );

    expect(result, LocationApplicationResult.rejected);
    expect(repository.persistenceCalls, 0);
    expect(identical(viewModel.dayResult, before), isTrue);
    expect(viewModel.city, 'İstanbul');
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}

Map<String, Object?> _observableSnapshot(PrayerViewModel viewModel) => {
      'city': viewModel.city,
      'manual': viewModel.isManualLocation,
      'zone': viewModel.dayResult?.zoneId,
      'day': viewModel.dayResult,
      'times': viewModel.prayerTimes,
      'method': viewModel.calculationMethodName,
      'next': viewModel.nextPrayer,
      'nextTime': viewModel.nextPrayerTime,
      'countdown': viewModel.timeUntilNextPrayer,
    };

void _expectSameObservableSnapshot(
  PrayerViewModel viewModel,
  Map<String, Object?> before,
) {
  final after = _observableSnapshot(viewModel);
  expect(after['city'], before['city']);
  expect(after['manual'], before['manual']);
  expect(after['zone'], before['zone']);
  expect(identical(after['day'], before['day']), isTrue);
  expect(identical(after['times'], before['times']), isTrue);
  expect(after['method'], before['method']);
  expect(after['next'], before['next']);
  expect(after['nextTime'], before['nextTime']);
  expect(after['countdown'], before['countdown']);
}

Future<Map<String, Object?>> _preferenceSnapshot() async {
  final preferences = await SharedPreferences.getInstance();
  return {
    for (final key in preferences.getKeys()) key: preferences.get(key),
  };
}

Future<void> _waitForDay(
  WidgetTester tester,
  PrayerViewModel viewModel,
) async {
  await tester.pump(const Duration(milliseconds: 1));
  for (var attempt = 0;
      attempt < 20 && viewModel.dayResult == null;
      attempt++) {
    await tester.pump();
  }
  expect(viewModel.dayResult, isNotNull);
}
