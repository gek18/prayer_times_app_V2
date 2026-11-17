import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('valid atomic snapshot wins over mixed legacy coordinates', () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1':
          '{"latitude":41.0,"longitude":29.0,"city":"Istanbul"}',
      'cached_lat': 1.0,
      'cached_lon': 2.0,
      'cached_city': 'Old',
    });
    final data = await LocationRepository().loadCachedLocation();
    expect(data?.latitude, 41.0);
    expect(data?.longitude, 29.0);
  });

  test('invalid snapshot is rejected instead of mixing legacy fields',
      () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1':
          '{"latitude":999.0,"longitude":29.0,"city":"Istanbul"}',
      'cached_lat': 41.0,
      'cached_lon': 29.0,
      'cached_city': 'Istanbul',
    });
    expect(await LocationRepository().loadCachedLocation(), isNull);
  });

  test('existing valid legacy cache remains usable', () async {
    SharedPreferences.setMockInitialValues({
      'cached_lat': 41.0,
      'cached_lon': 29.0,
      'cached_city': 'Istanbul',
    });
    expect((await LocationRepository().loadCachedLocation())?.latitude, 41.0);
  });

  test('manual location remains authoritative until explicitly cleared',
      () async {
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1':
          '{"latitude":52.5,"longitude":13.4,"city":"Berlin","countryCode":"DE","isManual":false}',
      'manual_location_snapshot_v1':
          '{"latitude":41.0,"longitude":29.0,"city":"Istanbul","countryCode":"TR","isManual":true}',
    });
    final repository = LocationRepository();
    expect((await repository.loadCachedLocation())?.city, 'Istanbul');
    expect((await repository.loadCachedLocation())?.isManual, isTrue);
    await repository.clearManualLocation();
    expect((await repository.loadCachedLocation())?.city, 'Berlin');
  });
}
