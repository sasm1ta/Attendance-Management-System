import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_management/attendance_monitor.dart';

void main() {
  group('Distance Formatting (formatDistance)', () {
    test('formats distances below 1000 m correctly as "<m> m"', () {
      expect(AttendanceMonitor.formatDistance(629), equals('629 m'));
      expect(AttendanceMonitor.formatDistance(629.4), equals('629 m'));
      expect(AttendanceMonitor.formatDistance(628.6), equals('629 m'));
      expect(AttendanceMonitor.formatDistance(0), equals('0 m'));
      expect(AttendanceMonitor.formatDistance(0.0), equals('0 m'));
      expect(AttendanceMonitor.formatDistance(999), equals('999 m'));
      expect(AttendanceMonitor.formatDistance(999.4), equals('999 m'));
    });

    test('formats mixed distances with kilometres and metres', () {
      expect(AttendanceMonitor.formatDistance(1250), equals('1 km 250 m'));
      expect(AttendanceMonitor.formatDistance(1249.7), equals('1 km 250 m'));
      expect(AttendanceMonitor.formatDistance(1250.4), equals('1 km 250 m'));
      expect(AttendanceMonitor.formatDistance(150955), equals('150 km 955 m'));
      expect(AttendanceMonitor.formatDistance(150954.5), equals('150 km 955 m'));
      expect(AttendanceMonitor.formatDistance(150954.8), equals('150 km 955 m'));
      expect(AttendanceMonitor.formatDistance(1001), equals('1 km 1 m'));
    });

    test('formats exact kilometres cleanly without 0 m remainder', () {
      expect(AttendanceMonitor.formatDistance(5000), equals('5 km'));
      expect(AttendanceMonitor.formatDistance(4999.8), equals('5 km'));
      expect(AttendanceMonitor.formatDistance(1000), equals('1 km'));
      expect(AttendanceMonitor.formatDistance(2000.0), equals('2 km'));
      expect(AttendanceMonitor.formatDistance(150000), equals('150 km'));
    });

    test('handles null, NaN, and Infinite distance gracefully', () {
      expect(AttendanceMonitor.formatDistance(null), equals('--'));
      expect(AttendanceMonitor.formatDistance(double.nan), equals('--'));
      expect(AttendanceMonitor.formatDistance(double.infinity), equals('--'));
      expect(AttendanceMonitor.formatDistance(double.negativeInfinity), equals('--'));
    });
  });

  group('Coordinates Extraction (extractExactCoordinates)', () {
    test('extracts direct latitude and longitude fields', () {
      final site = {'latitude': 13.0827, 'longitude': 80.2707};
      final coords = AttendanceMonitor.extractExactCoordinates(site);
      expect(coords, isNotNull);
      expect(coords!['latitude'], closeTo(13.0827, 0.0001));
      expect(coords['longitude'], closeTo(80.2707, 0.0001));
    });

    test('extracts lat and lng alias fields', () {
      final site = {'lat': '12.9716', 'lng': '77.5946'};
      final coords = AttendanceMonitor.extractExactCoordinates(site);
      expect(coords, isNotNull);
      expect(coords!['latitude'], closeTo(12.9716, 0.0001));
      expect(coords['longitude'], closeTo(77.5946, 0.0001));
    });

    test('auto-detects and corrects swapped latitude and longitude', () {
      // Case 1: Swapped Indian coordinates (lat: 80.27, lng: 13.08)
      final site1 = {'lat': 80.2707, 'lng': 13.0827};
      final coords1 = AttendanceMonitor.extractExactCoordinates(site1);
      expect(coords1, isNotNull);
      expect(coords1!['latitude'], closeTo(13.0827, 0.0001));
      expect(coords1['longitude'], closeTo(80.2707, 0.0001));

      // Case 2: Physically impossible latitude > 90 (e.g. lat: 105.0, lng: 13.0)
      final site2 = {'latitude': 105.2707, 'longitude': 13.0827};
      final coords2 = AttendanceMonitor.extractExactCoordinates(site2);
      expect(coords2, isNotNull);
      expect(coords2!['latitude'], closeTo(13.0827, 0.0001));
      expect(coords2['longitude'], closeTo(105.2707, 0.0001));
    });

    test('extracts from nested location / coordinates map', () {
      final site = {
        'location': {'lat': 11.6643, 'lon': 78.1460}
      };
      final coords = AttendanceMonitor.extractExactCoordinates(site);
      expect(coords, isNotNull);
      expect(coords!['latitude'], closeTo(11.6643, 0.0001));
      expect(coords['longitude'], closeTo(78.1460, 0.0001));
    });

    test('extracts center point from bounding box corners (lat1, lng1, lat2, lng2)', () {
      final site = {
        'lat1': 10.0,
        'lng1': 70.0,
        'lat2': 12.0,
        'lng2': 74.0,
      };
      final coords = AttendanceMonitor.extractExactCoordinates(site);
      expect(coords, isNotNull);
      expect(coords!['latitude'], closeTo(11.0, 0.0001));
      expect(coords['longitude'], closeTo(72.0, 0.0001));
    });

    test('rejects completely invalid coordinates', () {
      expect(AttendanceMonitor.extractExactCoordinates({'lat': 120.0, 'lng': 200.0}), isNull);
      expect(AttendanceMonitor.extractExactCoordinates({'name': 'Site without coords'}), isNull);
    });
  });

  group('Distance Calculation (distanceToSiteMeters)', () {
    test('returns exact 0.0 when coordinates match site location', () {
      final site = {'latitude': 13.0827, 'longitude': 80.2707};
      final dist = AttendanceMonitor.distanceToSiteMeters(13.0827, 80.2707, site);
      expect(dist, equals(0.0));
    });

    test('calculates accurate geodesic distance to exact coordinates', () {
      // Chennai Central (13.0827, 80.2707) to Egmore (~13.0732, 80.2609) is ~1.5 km
      final site = {'latitude': 13.0732, 'longitude': 80.2609};
      final dist = AttendanceMonitor.distanceToSiteMeters(13.0827, 80.2707, site);
      expect(dist, isNotNull);
      expect(dist!, greaterThan(1400));
      expect(dist, lessThan(1700));
      final formatted = AttendanceMonitor.formatDistance(dist);
      expect(formatted, contains('1 km'));
    });

    test('correctly identifies nearest site and distances across multiple project sites', () {
      final employeeLat = 13.0827; // Chennai Central
      final employeeLng = 80.2707;

      final sites = [
        {
          'id': 'chennai_site',
          'name': 'Chennai Office',
          'latitude': 13.0850,
          'longitude': 80.2750,
        },
        {
          'id': 'salem_site',
          'name': 'Salem Factory',
          'latitude': 11.6643,
          'longitude': 78.1460,
        },
      ];

      final distChennai = AttendanceMonitor.distanceToSiteMeters(employeeLat, employeeLng, sites[0]);
      final distSalem = AttendanceMonitor.distanceToSiteMeters(employeeLat, employeeLng, sites[1]);

      expect(distChennai, isNotNull);
      expect(distSalem, isNotNull);
      expect(distChennai!, lessThan(distSalem!));
      expect(distChennai, lessThan(1000)); // ~530m
      expect(distSalem, greaterThan(250000)); // ~280 km

      final formattedChennai = AttendanceMonitor.formatDistance(distChennai);
      final formattedSalem = AttendanceMonitor.formatDistance(distSalem);

      expect(formattedChennai, endsWith('m'));
      expect(formattedSalem, contains('km'));

      final nearest = AttendanceMonitor.findNearestSite(employeeLat, employeeLng, sites);
      expect(nearest, isNotNull);
      expect(nearest!.site['id'], equals('chennai_site'));
      expect(nearest.distanceMeters, equals(distChennai));
    });

    test('returns null for invalid employee coordinates', () {
      final site = {'latitude': 13.0827, 'longitude': 80.2707};
      expect(AttendanceMonitor.distanceToSiteMeters(95.0, 80.0, site), isNull);
      expect(AttendanceMonitor.distanceToSiteMeters(double.nan, 80.0, site), isNull);
    });
  });
}
