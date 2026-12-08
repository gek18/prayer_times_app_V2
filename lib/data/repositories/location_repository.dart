import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/services/native_dialog_coordinator.dart';
import '../services/prayer_location_zone.dart';

final locationRepositoryProvider = Provider((ref) => LocationRepository(
      dialogCoordinator: ref.read(nativeDialogCoordinatorProvider),
    ));

enum LocationAccessIssue {
  permissionDenied,
  permissionPermanentlyDenied,
  servicesDisabled,
}

class LocationAccessFailure implements Exception {
  const LocationAccessFailure(this.issue);

  final LocationAccessIssue issue;
}

class LocationData {
  const LocationData({
    required this.latitude,
    required this.longitude,
    required this.city,
    required this.zoneId,
    this.countryCode,
    this.region,
    this.isManual = false,
  });

  final double latitude;
  final double longitude;
  final String city;
  final String? countryCode;
  final String? region;
  final String zoneId;
  final bool isManual;
}

class LocationRepository {
  LocationRepository({
    Future<List<Location>> Function(String query)? addressResolver,
    Future<List<Placemark>> Function(double latitude, double longitude)?
        placemarkResolver,
    Future<SharedPreferences> Function()? preferencesLoader,
    NativeDialogCoordinator? dialogCoordinator,
  })  : _addressResolver = addressResolver,
        _placemarkResolver = placemarkResolver,
        _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
        _dialogCoordinator = dialogCoordinator ?? NativeDialogCoordinator();

  static const String _kAppliedSnapshot = 'applied_location_snapshot_v1';
  static const String _kCachedSnapshot = 'cached_location_snapshot_v1';
  static const String _kManualSnapshot = 'manual_location_snapshot_v1';
  static const String _kCachedLat = 'cached_lat';
  static const String _kCachedLon = 'cached_lon';
  static const String _kCachedCity = 'cached_city';

  late final Geocoding _geocoding = Geocoding();
  final Future<List<Location>> Function(String query)? _addressResolver;
  final Future<List<Placemark>> Function(double latitude, double longitude)?
      _placemarkResolver;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final NativeDialogCoordinator _dialogCoordinator;

  Future<LocationData?> loadCachedLocation() =>
      _loadCachedLocation(migrateLegacy: true);

  /// Reads the active location without repairing or migrating legacy storage.
  ///
  /// Candidate resolution uses this form so looking up a current position
  /// never writes preferences.
  Future<LocationData?> loadCachedLocationReadOnly() =>
      _loadCachedLocation(migrateLegacy: false);

  Future<LocationData?> _loadCachedLocation({
    required bool migrateLegacy,
  }) async {
    final prefs = await _preferencesLoader();
    await prefs.reload();
    final appliedSnapshot = prefs.getString(_kAppliedSnapshot);
    final manualSnapshot = prefs.getString(_kManualSnapshot);
    final cachedSnapshot = prefs.getString(_kCachedSnapshot);
    final snapshot = appliedSnapshot ?? manualSnapshot ?? cachedSnapshot;
    if (snapshot != null) {
      try {
        final json = jsonDecode(snapshot);
        if (json is Map<String, dynamic>) {
          final lat = json['latitude'];
          final lon = json['longitude'];
          final city = json['city'];
          final countryCode = json['countryCode'];
          final region = json['region'];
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
              region: region is String ? region : null,
              isManual: isManual == true,
            );
            final sourceKey = appliedSnapshot != null
                ? _kAppliedSnapshot
                : manualSnapshot != null
                    ? _kManualSnapshot
                    : _kCachedSnapshot;
            if (migrateLegacy &&
                sourceKey != _kAppliedSnapshot &&
                storedZone != zoneId) {
              await prefs.setString(sourceKey, jsonEncode(_snapshot(data)));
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
      if (migrateLegacy) {
        await prefs.setString(_kCachedSnapshot, jsonEncode(_snapshot(data)));
      }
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
        'region': data.region,
        'zoneId': data.zoneId,
        'isManual': data.isManual,
      };

  Future<LocationData> fetchCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
  }) async {
    final freshLocation = await resolveCurrentLocation(
      oldLat: oldLat,
      oldLon: oldLon,
      forceFresh: forceFresh,
    );
    final prefs = await _preferencesLoader();
    await prefs.setString(
      _kCachedSnapshot,
      jsonEncode(_snapshot(freshLocation)),
    );
    await prefs.setDouble(_kCachedLat, freshLocation.latitude);
    await prefs.setDouble(_kCachedLon, freshLocation.longitude);
    await prefs.setString(_kCachedCity, freshLocation.city);
    return freshLocation;
  }

  /// Android declares approximate location only. Android snaps approximate
  /// fixes to a grid whose step equals the coarse accuracy (about 2 km is
  /// typical), so a stationary device can jump one diagonal step. Such fixes
  /// in the same verified zone keep the saved place instead of re-geocoding.
  static double get _sameLocationRadiusMeters =>
      defaultTargetPlatform == TargetPlatform.android ? 3000 : 100;

  /// Resolves the current device position without persisting it.
  ///
  /// Permission and GPS access occur only when this method is explicitly
  /// called by a user action or existing foreground refresh flow.
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async {
    final isEnabled = await Geolocator.isLocationServiceEnabled();
    if (!isEnabled) {
      throw const LocationAccessFailure(LocationAccessIssue.servicesDisabled);
    }

    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.deniedForever) {
      throw const LocationAccessFailure(
          LocationAccessIssue.permissionPermanentlyDenied);
    }

    if (permission == LocationPermission.denied && requestPermission) {
      permission = await _dialogCoordinator.run(
        Geolocator.requestPermission,
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationAccessFailure(
          LocationAccessIssue.permissionPermanentlyDenied);
    }
    if (permission == LocationPermission.denied) {
      throw const LocationAccessFailure(LocationAccessIssue.permissionDenied);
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
        final cached = await loadCachedLocationReadOnly();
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

      if (distance < _sameLocationRadiusMeters) {
        final cached = await loadCachedLocationReadOnly();
        // Distance alone is unsafe at a zone boundary. Reuse only if the
        // fresh coordinate belongs to the same verified zone.
        if (cached != null && !cached.isManual && cached.zoneId == zoneId) {
          return cached;
        }
      }
    }

    String cityName = "مدينة غير معروفة";
    String? region;
    String? countryCode;

    try {
      final placemarks =
          await (_placemarkResolver ?? _geocoding.placemarkFromCoordinates)(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        countryCode = p.isoCountryCode;
        region = p.administrativeArea;

        cityName = p.locality?.trim().isNotEmpty == true
            ? p.locality!
            : p.administrativeArea ?? "مدينة غير معروفة";
      }
    } catch (_) {
      cityName = "مدينة غير معروفة";
    }

    final freshLocation = LocationData(
      latitude: position.latitude,
      longitude: position.longitude,
      city: cityName,
      zoneId: zoneId,
      countryCode: countryCode,
      region: region,
    );
    if (!_validCoordinates(
        freshLocation.latitude, freshLocation.longitude, freshLocation.city)) {
      throw StateError('Invalid location data');
    }
    return freshLocation;
  }

  /// Resolves genuine provider matches without changing applied state.
  ///
  /// The platform geocoder may limit result count and geographic coverage.
  /// Each unique coordinate is reverse-geocoded at most once.
  Future<List<LocationData>> resolveManualLocationCandidates(
    String query,
  ) async {
    final text = query.trim();
    if (text.length < 2) throw ArgumentError.value(query, 'query');
    final matches = await (_addressResolver ?? _geocoding.locationFromAddress)(
      text,
    );
    final unique = <String, Location>{};
    for (final match in matches) {
      if (!_validCoordinates(match.latitude, match.longitude, text)) continue;
      final key = '${match.latitude.toStringAsFixed(6)},'
          '${match.longitude.toStringAsFixed(6)}';
      unique.putIfAbsent(key, () => match);
    }

    final candidates = <LocationData>[];
    for (final match in unique.values) {
      final zoneId = PrayerLocationZone.forCoordinates(
        match.latitude,
        match.longitude,
      );
      List<Placemark> placemarks = const [];
      try {
        placemarks =
            await (_placemarkResolver ?? _geocoding.placemarkFromCoordinates)(
          match.latitude,
          match.longitude,
        );
      } catch (_) {
        // Reverse-geocoding is enrichment only. Keep the query label as the
        // explicit fallback when the provider cannot name this coordinate.
      }
      final place = placemarks.isEmpty ? null : placemarks.first;
      final city = place?.locality?.trim().isNotEmpty == true
          ? place!.locality!.trim()
          : place?.subAdministrativeArea?.trim().isNotEmpty == true
              ? place!.subAdministrativeArea!.trim()
              : text;
      final candidate = LocationData(
        latitude: match.latitude,
        longitude: match.longitude,
        city: city,
        region: place?.administrativeArea?.trim(),
        zoneId: zoneId,
        countryCode: place?.isoCountryCode?.trim(),
        isManual: true,
      );
      if (_validCoordinates(
        candidate.latitude,
        candidate.longitude,
        candidate.city,
      )) {
        candidates.add(candidate);
      }
    }
    candidates.sort((a, b) {
      final city = a.city.toLowerCase().compareTo(b.city.toLowerCase());
      if (city != 0) return city;
      final country = (a.countryCode ?? '').compareTo(b.countryCode ?? '');
      if (country != 0) return country;
      final region = (a.region ?? '').compareTo(b.region ?? '');
      if (region != 0) return region;
      final latitude = a.latitude.compareTo(b.latitude);
      return latitude != 0 ? latitude : a.longitude.compareTo(b.longitude);
    });
    return List.unmodifiable(candidates);
  }

  /// Commits one previously resolved and explicitly confirmed location.
  ///
  /// This is a single-key write, not an ACID transaction across storage,
  /// application memory, or platform notification APIs.
  Future<void> persistAppliedLocation(LocationData candidate) async {
    if (!_validCoordinates(
      candidate.latitude,
      candidate.longitude,
      candidate.city,
    )) {
      throw const LocationCandidateFailure('invalid_candidate');
    }
    try {
      final verifiedZone = PrayerLocationZone.forCoordinates(
        candidate.latitude,
        candidate.longitude,
      );
      if (verifiedZone != candidate.zoneId) {
        throw const LocationCandidateFailure('zone_mismatch');
      }
    } on PrayerLocationZoneFailure {
      rethrow;
    }

    final prefs = await _preferencesLoader();
    try {
      await prefs.reload();
    } catch (error) {
      throw LocationPersistenceFailure('preflight_read_failed', error);
    }
    final previous = prefs.getString(_kAppliedSnapshot);
    final encoded = jsonEncode(_snapshot(candidate));
    Object? writeError;
    try {
      final didWrite = await prefs.setString(_kAppliedSnapshot, encoded);
      if (didWrite) return;
      writeError = const LocationPersistenceFailure('write');
    } catch (error) {
      writeError = error;
    }

    try {
      await prefs.reload();
      if (prefs.getString(_kAppliedSnapshot) == encoded) return;
      if (prefs.getString(_kAppliedSnapshot) == previous) {
        throw LocationPersistenceFailure('write_not_verified', writeError);
      }
    } catch (error) {
      writeError = error;
    }

    final restored = await _restoreAppliedSnapshot(prefs, previous);
    if (restored) {
      throw LocationPersistenceFailure('write_not_verified', writeError);
    }
    throw LocationPersistenceFailure('verification_indeterminate', writeError);
  }

  Future<bool> _restoreAppliedSnapshot(
    SharedPreferences prefs,
    String? previous,
  ) async {
    try {
      if (previous == null) {
        await prefs.remove(_kAppliedSnapshot);
      } else {
        await prefs.setString(_kAppliedSnapshot, previous);
      }
      await prefs.reload();
      return prefs.getString(_kAppliedSnapshot) == previous;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearManualLocation() async {
    final prefs = await _preferencesLoader();
    await prefs.remove(_kManualSnapshot);
  }
}

class LocationPersistenceFailure implements Exception {
  const LocationPersistenceFailure(this.code, [this.cause]);

  final String code;
  final Object? cause;

  @override
  String toString() => 'LocationPersistenceFailure($code)';
}

class LocationCandidateFailure implements Exception {
  const LocationCandidateFailure(this.code);

  final String code;

  @override
  String toString() => 'LocationCandidateFailure($code)';
}
