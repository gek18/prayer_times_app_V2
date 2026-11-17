import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/timezone.dart' as tz;

import 'prayer_location_zone.dart';

class LocalTimezone {
  /// Returns true when the device's IANA timezone differs from the current one.
  static Future<bool> refresh() async {
    PrayerLocationZone.ensureDatabase();
    final info = await FlutterTimezone.getLocalTimezone();
    final location = tz.getLocation(info.identifier);
    if (tz.local.name == location.name) return false;
    tz.setLocalLocation(location);
    return true;
  }

  static void useFallbackIfNeeded() {
    PrayerLocationZone.ensureDatabase();
    tz.setLocalLocation(tz.UTC);
  }
}
