import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:prayer_times_app/data/repositories/location_repository.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RejectingStore extends InMemorySharedPreferencesStore {
  _RejectingStore(super.data) : super.withData();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.applied_location_snapshot_v1') return false;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': 'legacy-location',
      'prayer_calculation_preferences_v1': 'keep-settings',
    });
  });

  test('resolves genuine ordered candidates without changing applied state',
      () async {
    var reverseCalls = 0;
    final repository = LocationRepository(
      addressResolver: (_) async => [
        _location(51.5072, -0.1276),
        _location(41.0082, 28.9784),
        _location(51.5072001, -0.1276001),
        _location(double.nan, 0),
        _location(91, 0),
      ],
      placemarkResolver: (latitude, _) async {
        reverseCalls++;
        if (latitude < 45) {
          return const [
            geocoding.Placemark(
              locality: 'İstanbul',
              administrativeArea: 'İstanbul Province',
              isoCountryCode: 'TR',
            ),
          ];
        }
        return const [
          geocoding.Placemark(
            locality: 'London',
            administrativeArea: 'Greater London',
            isoCountryCode: 'GB',
          ),
        ];
      },
    );

    final before = await _preferenceSnapshot();
    final candidates =
        await repository.resolveManualLocationCandidates('London');
    final after = await _preferenceSnapshot();

    expect(candidates, hasLength(2));
    expect(
        candidates.map((candidate) => candidate.city), ['İstanbul', 'London']);
    expect(candidates.first.countryCode, 'TR');
    expect(candidates.first.region, 'İstanbul Province');
    expect(candidates.last.zoneId, 'Europe/London');
    expect(candidates.every((candidate) => candidate.isManual), isTrue);
    expect(reverseCalls, 2, reason: 'duplicate coordinates are enriched once');
    expect(after, before, reason: 'resolution is read-only');
  });

  test('returns an empty list for no or invalid provider results', () async {
    final empty = LocationRepository(addressResolver: (_) async => const []);
    expect(await empty.resolveManualLocationCandidates('Somewhere'), isEmpty);

    final invalid = LocationRepository(
      addressResolver: (_) async => [_location(100, 0)],
      placemarkResolver: (_, __) async => const [],
    );
    expect(
      await invalid.resolveManualLocationCandidates('Somewhere'),
      isEmpty,
    );
  });

  test('address and timezone failures remain visible to the caller', () async {
    final geocodingFailure = LocationRepository(
      addressResolver: (_) async => throw StateError('provider unavailable'),
    );
    await expectLater(
      geocodingFailure.resolveManualLocationCandidates('London'),
      throwsStateError,
    );

    final timezoneFailure = LocationRepository(
      addressResolver: (_) async => [_location(0, -140)],
      placemarkResolver: (_, __) async => const [],
    );
    await expectLater(
      timezoneFailure.resolveManualLocationCandidates('Sea'),
      throwsA(isA<Exception>()),
    );
  });

  test('reverse geocoding failure uses only the entered query fallback',
      () async {
    final repository = LocationRepository(
      addressResolver: (_) async => [_location(41.0082, 28.9784)],
      placemarkResolver: (_, __) async => throw StateError('reverse failure'),
    );
    final candidates =
        await repository.resolveManualLocationCandidates('Kadıköy, Türkiye');
    expect(candidates, hasLength(1));
    expect(candidates.single.city, 'Kadıköy, Türkiye');
    expect(candidates.single.countryCode, isNull);
    expect(candidates.single.region, isNull);
  });

  test('persist writes one validated applied snapshot', () async {
    final repository = LocationRepository();
    const candidate = LocationData(
      latitude: 51.5072,
      longitude: -0.1276,
      city: 'London',
      countryCode: 'GB',
      region: 'Greater London',
      zoneId: 'Europe/London',
      isManual: true,
    );
    await repository.persistAppliedLocation(candidate);

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('applied_location_snapshot_v1'), isNotNull);
    expect(preferences.getString('manual_location_snapshot_v1'), isNull);
    expect(preferences.getString('cached_location_snapshot_v1'),
        'legacy-location');
    final loaded = await repository.loadCachedLocation();
    expect(loaded?.city, candidate.city);
    expect(loaded?.latitude, candidate.latitude);
    expect(loaded?.longitude, candidate.longitude);
    expect(loaded?.zoneId, candidate.zoneId);
    expect(loaded?.countryCode, candidate.countryCode);
    expect(loaded?.region, candidate.region);
    expect(loaded?.isManual, isTrue);
  });

  test('persist rejects invalid coordinates and mismatched zone', () async {
    final repository = LocationRepository();
    await expectLater(
      repository.persistAppliedLocation(
        const LocationData(
          latitude: double.nan,
          longitude: 0,
          city: 'Bad',
          zoneId: 'Europe/Istanbul',
        ),
      ),
      throwsA(isA<LocationCandidateFailure>()),
    );
    await expectLater(
      repository.persistAppliedLocation(
        const LocationData(
          latitude: 41.0082,
          longitude: 28.9784,
          city: 'Istanbul',
          zoneId: 'Europe/London',
        ),
      ),
      throwsA(isA<LocationCandidateFailure>()),
    );
  });

  test('false persistence result is read back and reported as a failure',
      () async {
    const previous = 'previous-applied-snapshot';
    SharedPreferences.setMockInitialValues({
      'applied_location_snapshot_v1': previous,
    });
    SharedPreferencesStorePlatform.instance = _RejectingStore(
      {'flutter.applied_location_snapshot_v1': previous},
    );
    final preferences = await SharedPreferences.getInstance();
    const candidate = LocationData(
      latitude: 51.5072,
      longitude: -0.1276,
      city: 'London',
      countryCode: 'GB',
      zoneId: 'Europe/London',
      isManual: true,
    );

    await expectLater(
      LocationRepository().persistAppliedLocation(candidate),
      throwsA(isA<LocationPersistenceFailure>()),
    );
    expect(
      preferences.getString('applied_location_snapshot_v1'),
      previous,
      reason: 'reload repairs SharedPreferences’ optimistic cache after false',
    );
  });
}

geocoding.Location _location(double latitude, double longitude) =>
    geocoding.Location(
      latitude: latitude,
      longitude: longitude,
      timestamp: DateTime.utc(2026, 1, 1),
    );

Future<Map<String, Object?>> _preferenceSnapshot() async {
  final preferences = await SharedPreferences.getInstance();
  return {
    for (final key in preferences.getKeys()) key: preferences.get(key),
  };
}
