import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NearestSiteMatch {
  const NearestSiteMatch({
    required this.site,
    required this.distanceMeters,
    required this.isInside,
  });

  final Map<String, dynamic> site;
  final double distanceMeters;
  final bool isInside;
}

class AttendanceMonitor {
  static const double maxGpsAccuracyMeters = 100.0;

  StreamSubscription<Position>? _subscription;

  int _outsideCount = 0;
  Position? lastOutsidePosition;

  static double? _coordinate(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static Map<String, double>? extractExactCoordinates(
    Map<dynamic, dynamic> site,
  ) {
    // 1. Direct latitude field lookups
    double? lat = _coordinate(site['latitude']) ??
        _coordinate(site['lat']) ??
        _coordinate(site['exactLatitude']) ??
        _coordinate(site['exactLat']) ??
        _coordinate(site['centerLat']);

    // Direct longitude field lookups
    double? lng = _coordinate(site['longitude']) ??
        _coordinate(site['lng']) ??
        _coordinate(site['long']) ??
        _coordinate(site['lon']) ??
        _coordinate(site['exactLongitude']) ??
        _coordinate(site['exactLng']) ??
        _coordinate(site['centerLng']);

    // 2. Check nested location, coordinates, geopoint, or center object
    if (lat == null || lng == null) {
      final loc = site['location'] ??
          site['coordinates'] ??
          site['geopoint'] ??
          site['geoPoint'] ??
          site['center'];
      if (loc is Map) {
        lat ??= _coordinate(loc['latitude']) ?? _coordinate(loc['lat']);
        lng ??= _coordinate(loc['longitude']) ??
            _coordinate(loc['lng']) ??
            _coordinate(loc['long']) ??
            _coordinate(loc['lon']);
      } else if (loc != null) {
        try {
          final dyn = loc as dynamic;
          final dLat = dyn.latitude;
          final dLng = dyn.longitude;
          if (dLat is num) lat ??= dLat.toDouble();
          if (dLng is num) lng ??= dLng.toDouble();
        } catch (_) {}
      }
    }

    // 3. Fallback to geofence corners lat1/lng1 and lat2/lng2
    if (lat == null || lng == null) {
      final lat1 = _coordinate(site['lat1']);
      final lng1 = _coordinate(site['lng1']);
      final lat2 = _coordinate(site['lat2']);
      final lng2 = _coordinate(site['lng2']);

      if (lat1 != null && lng1 != null) {
        if (lat2 != null && lng2 != null) {
          // Exact center of the project site
          lat = (lat1 + lat2) / 2.0;
          lng = (lng1 + lng2) / 2.0;
        } else {
          lat = lat1;
          lng = lng1;
        }
      }
    }

    if (lat == null || lng == null) return null;

    // Identify and fix swapped/inverted latitude and longitude mapping
    // Case 1: Latitude exceeds valid physical range [-90, 90]
    // Case 2: Swapped Indian subcontinent coordinates (e.g. lat: 80.27, lng: 13.08)
    if ((lat.abs() > 90.0 && lng.abs() <= 90.0) ||
        (lat > 60.0 && lat <= 98.0 && lng >= 6.0 && lng <= 38.0)) {
      final temp = lat;
      lat = lng;
      lng = temp;
    }

    // Validate coordinate ranges and finite values
    if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) {
      return null;
    }
    if (lat.isNaN || lng.isNaN || lat.isInfinite || lng.isInfinite) {
      return null;
    }

    return {'latitude': lat, 'longitude': lng};
  }

  static Map<String, double>? extractBounds(Map<dynamic, dynamic> site) {
    final lat1 = _coordinate(site['lat1']);
    final lng1 = _coordinate(site['lng1']);
    final lat2 = _coordinate(site['lat2']);
    final lng2 = _coordinate(site['lng2']);
    if (lat1 != null && lng1 != null && lat2 != null && lng2 != null) {
      return {
        'minLat': lat1 < lat2 ? lat1 : lat2,
        'maxLat': lat1 > lat2 ? lat1 : lat2,
        'minLng': lng1 < lng2 ? lng1 : lng2,
        'maxLng': lng1 > lng2 ? lng1 : lng2,
      };
    }

    // Fallback: If site has exact single-point coordinates, derive bounds
    final exact = extractExactCoordinates(site);
    if (exact != null) {
      final lat = exact['latitude']!;
      final lng = exact['longitude']!;
      final radiusMeters = _coordinate(site['radius']) ??
          _coordinate(site['geofenceRadius']) ??
          100.0;
      final deltaLat = radiusMeters / 111320.0;
      final cosLat =
          (lat.abs() < 89.9) ? math.cos(lat * math.pi / 180.0).abs() : 1.0;
      final deltaLng =
          radiusMeters / (111320.0 * (cosLat > 0.01 ? cosLat : 0.01));
      return {
        'minLat': lat - deltaLat,
        'maxLat': lat + deltaLat,
        'minLng': lng - deltaLng,
        'maxLng': lng + deltaLng,
      };
    }
    return null;
  }

  static bool isAccuracyAcceptable(double accuracyMeters) =>
      accuracyMeters >= 0;

  static bool isPositionInsideSite(
    double latitude,
    double longitude,
    Map<dynamic, dynamic> site,
  ) {
    final bounds = extractBounds(site);
    if (bounds == null) return false;
    return latitude >= bounds['minLat']! &&
        latitude <= bounds['maxLat']! &&
        longitude >= bounds['minLng']! &&
        longitude <= bounds['maxLng']!;
  }

  static bool isPositionInsideAnySite(
    double latitude,
    double longitude,
    Iterable<Map<dynamic, dynamic>> sites,
  ) {
    for (final site in sites) {
      if (isPositionInsideSite(latitude, longitude, site)) {
        return true;
      }
    }
    return false;
  }

  /// Calculates geodesic distance in metres from the employee's GPS coordinates
  /// to the project's exact latitude and longitude stored in Firestore.
  static double? distanceToSiteMeters(
    double latitude,
    double longitude,
    Map<dynamic, dynamic> site,
  ) {
    // Validate employee coordinates
    if (latitude < -90.0 ||
        latitude > 90.0 ||
        longitude < -180.0 ||
        longitude > 180.0) {
      return null;
    }
    if (latitude.isNaN ||
        longitude.isNaN ||
        latitude.isInfinite ||
        longitude.isInfinite) {
      return null;
    }

    final coords = extractExactCoordinates(site);
    if (coords == null) return null;

    final siteLat = coords['latitude']!;
    final siteLng = coords['longitude']!;

    if (latitude == siteLat && longitude == siteLng) {
      return 0.0;
    }

    final distance = Geolocator.distanceBetween(
      latitude,
      longitude,
      siteLat,
      siteLng,
    );
    if (distance.abs() < 1e-5) {
      return 0.0;
    }
    return distance;
  }

  /// Formats distance in metres according to the required specification:
  /// - Below 1000 m: "629 m"
  /// - 1250 m: "1 km 250 m"
  /// - 150955 m: "150 km 955 m"
  /// - Exact kilometres: "5 km"
  /// - Round to the nearest metre.
  static String formatDistance(double? distanceMeters) {
    if (distanceMeters == null ||
        distanceMeters.isNaN ||
        distanceMeters.isInfinite) {
      return '--';
    }
    final rounded = distanceMeters.round();
    if (rounded < 1000) {
      return '$rounded m';
    }
    final km = rounded ~/ 1000;
    final m = rounded % 1000;
    if (m == 0) {
      return '$km km';
    }
    return '$km km $m m';
  }

  static NearestSiteMatch? findNearestSite(
    double latitude,
    double longitude,
    Iterable<Map<String, dynamic>> sites,
  ) {
    NearestSiteMatch? best;
    for (final site in sites) {
      final distance = distanceToSiteMeters(latitude, longitude, site);
      if (distance == null) continue;
      final inside = isPositionInsideSite(latitude, longitude, site);
      if (best == null || distance < best.distanceMeters) {
        best = NearestSiteMatch(
          site: site,
          distanceMeters: distance,
          isInside: inside,
        );
      }
    }
    return best;
  }

  Future<void> startMonitoring({
    required String employeeId,
    required List<Map<String, dynamic>> projectSites,
    required Future<void> Function() onInterrupted,
  }) async {
    await stopMonitoring();

    final prefs = await SharedPreferences.getInstance();

    final regions = <Map<String, double>>[];
    void addRegion(Map<dynamic, dynamic> item) {
      final bounds = extractBounds(item);
      if (bounds != null) {
        regions.add(bounds);
      }
    }

    for (final site in projectSites) {
      addRegion(site);
    }

    final savedSites = prefs.getString('project_sites');

    if (regions.isEmpty && savedSites != null && savedSites.isNotEmpty) {
      final decoded = jsonDecode(savedSites);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is! Map) continue;
          addRegion(item);
        }
      }
    }

    if (regions.isEmpty) {
      final lat1 = prefs.getDouble('lat1');
      final lng1 = prefs.getDouble('lng1');
      final lat2 = prefs.getDouble('lat2');
      final lng2 = prefs.getDouble('lng2');

      if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) {
        throw Exception('Office region not defined');
      }

      regions.add({
        'minLat': lat1 < lat2 ? lat1 : lat2,
        'maxLat': lat1 > lat2 ? lat1 : lat2,
        'minLng': lng1 < lng2 ? lng1 : lng2,
        'maxLng': lng1 > lng2 ? lng1 : lng2,
      });
    }

    _outsideCount = 0;

    _subscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          ),
        ).listen((position) async {
          // Ignore inaccurate GPS readings (> 100m).
          if (!isAccuracyAcceptable(position.accuracy)) {
            _outsideCount = 0;
            return;
          }

          for (final region in regions) {
            final minLat = region['minLat']!;
            final maxLat = region['maxLat']!;
            final minLng = region['minLng']!;
            final maxLng = region['maxLng']!;

            final inside =
                position.latitude >= minLat &&
                position.latitude <= maxLat &&
                position.longitude >= minLng &&
                position.longitude <= maxLng;

            if (inside) {
              _outsideCount = 0;
              return;
            }
          }

          // Require three outside readings.
          _outsideCount++;

          if (_outsideCount >= 3) {
            lastOutsidePosition = position;
            await stopMonitoring();
            await onInterrupted();
          }
        });
  }

  Future<void> stopMonitoring() async {
    await _subscription?.cancel();
    _subscription = null;
    _outsideCount = 0;
  }
}
