import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone_finder/timezone_finder.dart';

class PrayerLocationZoneFailure implements Exception {
  const PrayerLocationZoneFailure(this.code);

  final String code;
}

/// Resolves a prayer location independently from the device clock zone.
class PrayerLocationZone {
  static void ensureDatabase() {
    if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
  }

  static String forCoordinates(double latitude, double longitude) {
    ensureDatabase();
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const PrayerLocationZoneFailure('invalid_coordinates');
    }
    try {
      // The package follows GeoJSON order: longitude, then latitude.
      final zone = findLocation(longitude, latitude);
      if (zone == null) {
        throw const PrayerLocationZoneFailure('outside_boundary');
      }
      return zone.name;
    } on PrayerLocationZoneFailure {
      rethrow;
    } catch (_) {
      throw const PrayerLocationZoneFailure('lookup_failed');
    }
  }

  static tz.Location fromVerifiedId(String? zoneId) {
    ensureDatabase();
    if (zoneId == null || zoneId.isEmpty) {
      throw const PrayerLocationZoneFailure('missing_zone');
    }
    try {
      return tz.getLocation(zoneId);
    } catch (_) {
      throw const PrayerLocationZoneFailure('unknown_zone');
    }
  }
}
