import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../services/prayer_location_zone.dart';

final locationRepositoryProvider = Provider((ref) => LocationRepository());

class LocationData {
  final double latitude;
  final double longitude;
  final String city;
  final String? countryCode;
  final String zoneId;
  final bool isManual;

  LocationData({
    required this.latitude,
    required this.longitude,
    required this.city,
    required this.zoneId,
    this.countryCode,
    this.isManual = false,
  });
}

class LocationRepository {
  static const String _kCachedSnapshot = 'cached_location_snapshot_v1';
  static const String _kManualSnapshot = 'manual_location_snapshot_v1';
  static const String _kCachedLat = 'cached_lat';
  static const String _kCachedLon = 'cached_lon';
  static const String _kCachedCity = 'cached_city';

  Future<LocationData?> loadCachedLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final manualSnapshot = prefs.getString(_kManualSnapshot);
    final snapshot = manualSnapshot ?? prefs.getString(_kCachedSnapshot);
    if (snapshot != null) {
      try {
        final json = jsonDecode(snapshot);
        if (json is Map<String, dynamic>) {
          final lat = json['latitude'];
          final lon = json['longitude'];
          final city = json['city'];
          final countryCode = json['countryCode'];
          final isManual = json['isManual'];
          if (lat is num &&
              lon is num &&
              city is String &&
              _validCoordinates(lat.toDouble(), lon.toDouble(), city)) {
            final storedZone = json['zoneId'];
            String zoneId;
            if (storedZone is String) {
              try {
                PrayerLocationZone.fromVerifiedId(storedZone);
                zoneId = storedZone;
              } on PrayerLocationZoneFailure {
                zoneId = PrayerLocationZone.forCoordinates(
                    lat.toDouble(), lon.toDouble());
              }
            } else {
              // Existing snapshots are migrated offline once, without GPS.
              zoneId = PrayerLocationZone.forCoordinates(
                  lat.toDouble(), lon.toDouble());
            }
            final data = LocationData(
              latitude: lat.toDouble(),
              longitude: lon.toDouble(),
              city: city,
              zoneId: zoneId,
              countryCode: countryCode is String ? countryCode : null,
              isManual: isManual == true,
            );
            if (storedZone != zoneId) {
              await prefs.setString(
                manualSnapshot == null ? _kCachedSnapshot : _kManualSnapshot,
                jsonEncode(_snapshot(data)),
              );
            }
            return data;
          }
        }
      } on PrayerLocationZoneFailure {
        rethrow;
      } catch (_) {
        return null;
      }
      return null;
    }

    final lat = prefs.getDouble(_kCachedLat);
    final lon = prefs.getDouble(_kCachedLon);
    final city = prefs.getString(_kCachedCity);

    if (lat != null && lon != null && city != null) {
      if (!_validCoordinates(lat, lon, city)) return null;
      final data = LocationData(
        latitude: lat,
        longitude: lon,
        city: city,
        zoneId: PrayerLocationZone.forCoordinates(lat, lon),
      );
      await prefs.setString(_kCachedSnapshot, jsonEncode(_snapshot(data)));
      return data;
    }
    return null;
  }

  static bool _validCoordinates(double lat, double lon, String city) =>
      lat.isFinite &&
      lon.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lon >= -180 &&
      lon <= 180 &&
      city.trim().isNotEmpty;

  static Map<String, Object?> _snapshot(LocationData data) => {
        'latitude': data.latitude,
        'longitude': data.longitude,
        'city': data.city,
        'countryCode': data.countryCode,
        'zoneId': data.zoneId,
        'isManual': data.isManual,
      };

  Future<LocationData> fetchCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
  }) async {
    final isEnabled = await Geolocator.isLocationServiceEnabled();
    if (!isEnabled) {
      throw Exception("Location services are disabled.");
    }

    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.deniedForever) {
      throw Exception("Location permission permanently denied.");
    }

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception("Location permission denied.");
      }
    }

    Position? position =
        forceFresh ? null : await Geolocator.getLastKnownPosition();
    if (position != null &&
        DateTime.now().difference(position.timestamp) >
            const Duration(minutes: 15)) {
      position = null;
    }

    try {
      position ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 10),
        ),
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw Exception("Location timed out"),
      );
    } catch (_) {
      throw Exception("Failed to get location");
    }

    String zoneId;
    try {
      zoneId = PrayerLocationZone.forCoordinates(
          position.latitude, position.longitude);
    } on PrayerLocationZoneFailure {
      // A verified snapshot may be reused only for exactly the same point.
      // Nearby coordinates can cross a civil time-zone border.
      if (position.latitude == oldLat && position.longitude == oldLon) {
        final cached = await loadCachedLocation();
        if (cached != null &&
            cached.latitude == position.latitude &&
            cached.longitude == position.longitude) {
          return cached;
        }
      }
      rethrow;
    }
    if (oldLat != null && oldLon != null) {
      final distance = Geolocator.distanceBetween(
        oldLat,
        oldLon,
        position.latitude,
        position.longitude,
      );

      if (distance < 100) {
        final cached = await loadCachedLocation();
        // Distance alone is unsafe at a zone boundary. Reuse only if the
        // fresh coordinate belongs to the same verified zone.
        if (cached != null && !cached.isManual && cached.zoneId == zoneId) {
          return cached;
        }
      }
    }

    String cityName = "مدينة غير معروفة";
    String? countryCode;

    try {
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        countryCode = p.isoCountryCode;

        cityName = p.locality?.trim().isNotEmpty == true
            ? p.locality!
            : p.administrativeArea ?? "مدينة غير معروفة";
      }
    } catch (_) {
      cityName = "مدينة غير معروفة";
    }

    final prefs = await SharedPreferences.getInstance();
    final freshLocation = LocationData(
      latitude: position.latitude,
      longitude: position.longitude,
      city: cityName,
      zoneId: zoneId,
      countryCode: countryCode,
    );
    if (!_validCoordinates(
        freshLocation.latitude, freshLocation.longitude, freshLocation.city)) {
      throw StateError('Invalid location data');
    }
    await prefs.setString(
      _kCachedSnapshot,
      jsonEncode(_snapshot(freshLocation)),
    );
    await prefs.setDouble(_kCachedLat, position.latitude);
    await prefs.setDouble(_kCachedLon, position.longitude);
    await prefs.setString(_kCachedCity, cityName);

    return freshLocation;
  }

  /// Uses the existing geocoder without requesting GPS or location permission.
  Future<LocationData> searchManualLocation(String query) async {
    final text = query.trim();
    if (text.length < 2) throw ArgumentError.value(query, 'query');
    final matches = await locationFromAddress(text);
    if (matches.isEmpty) throw StateError('No matching location');
    final match = matches.first;
    List<Placemark> placemarks;
    try {
      placemarks = await placemarkFromCoordinates(
        match.latitude,
        match.longitude,
      );
    } catch (_) {
      placemarks = [];
    }
    final place = placemarks.isEmpty ? null : placemarks.first;
    final data = LocationData(
      latitude: match.latitude,
      longitude: match.longitude,
      city: place?.locality?.isNotEmpty == true ? place!.locality! : text,
      zoneId:
          PrayerLocationZone.forCoordinates(match.latitude, match.longitude),
      countryCode: place?.isoCountryCode,
      isManual: true,
    );
    if (!_validCoordinates(data.latitude, data.longitude, data.city)) {
      throw StateError('Invalid location data');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kManualSnapshot,
      jsonEncode(_snapshot(data)),
    );
    return data;
  }

  Future<void> clearManualLocation() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kManualSnapshot);
  }
}
