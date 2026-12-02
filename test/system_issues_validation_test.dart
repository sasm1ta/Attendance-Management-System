import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_management/attendance_monitor.dart';
import 'package:attendance_management/attendance_report_calculator.dart';
import 'package:attendance_management/attendance_storage.dart';

void main() {
  group('Part 1 - Employee UI & Geofence Validation', () {
    test('GPS accuracy acceptance allows weak signals above 100m', () {
      expect(AttendanceMonitor.isAccuracyAcceptable(5.0), isTrue);
      expect(AttendanceMonitor.isAccuracyAcceptable(100.0), isTrue);
      expect(AttendanceMonitor.isAccuracyAcceptable(350.0), isTrue);
      expect(AttendanceMonitor.isAccuracyAcceptable(-1.0), isFalse);
    });

    test('Nearest project site detection and distance calculation', () {
      final sites = [
        {
          'id': 'site_chennai',
          'name': 'Chennai Office',
          'lat1': 13.0800,
          'lng1': 80.2700,
          'lat2': 13.0850,
          'lng2': 80.2750,
        },
        {
          'id': 'site_salem',
          'name': 'Salem Site',
          'lat1': 11.6600,
          'lng1': 78.1400,
          'lat2': 11.6650,
          'lng2': 78.1450,
        },
      ];

      // Point inside Salem
      final insideSalem = AttendanceMonitor.isPositionInsideSite(
        11.6620,
        78.1420,
        sites[1],
      );
      expect(insideSalem, isTrue);

      // Point outside Salem
      final outsideSalem = AttendanceMonitor.isPositionInsideSite(
        11.7000,
        78.2000,
        sites[1],
      );
      expect(outsideSalem, isFalse);

      final nearest = AttendanceMonitor.findNearestSite(11.6620, 78.1420, sites);
      expect(nearest, isNotNull);
      expect(nearest!.site['name'], 'Salem Site');
      expect(nearest.isInside, isTrue);
    });
  });

  group('Part 3 - Attendance & Multiple Sessions', () {
    test('Session states and active checking', () {
      final activeSession = {
        'employeeId': 'EMP001',
        'date': '2026-11-27',
        'checkInTime': '2026-11-27T08:00:00',
        'checkOutTime': null,
        'status': 'Present',
        'active': true,
      };
      expect(AttendanceStorage.isActiveSession(activeSession), isTrue);

      final checkedOutSession = {
        'employeeId': 'EMP001',
        'date': '2026-11-27',
        'checkInTime': '2026-11-27T08:00:00',
        'checkOutTime': '2026-11-27T12:00:00',
        'status': 'Completed',
        'active': false,
      };
      expect(AttendanceStorage.isActiveSession(checkedOutSession), isFalse);

      final lunchSession = {
        'employeeId': 'EMP001',
        'date': '2026-11-27',
        'checkInTime': '2026-11-27T08:00:00',
        'checkOutTime': null,
        'status': 'Lunch Break',
        'active': true,
      };
      expect(AttendanceStorage.isActiveSession(lunchSession), isTrue);
    });

    test('Multiple sessions on same day calculation and duration', () {
      final sessions = [
        {
          'employeeId': 'EMP001',
          'date': '2026-11-27',
          'checkInTime': '2026-11-27T08:00:00',
          'checkOutTime': '2026-11-27T12:00:00',
          'workingDurationSeconds': 14400,
          'status': 'Completed',
        },
        {
          'employeeId': 'EMP001',
          'date': '2026-11-27',
          'checkInTime': '2026-11-27T13:00:00',
          'checkOutTime': '2026-11-27T17:00:00',
          'workingDurationSeconds': 14400,
          'status': 'Completed',
        },
      ];

      final daySummary = AttendanceReportCalculator.summarize(sessions);
      final day = daySummary[AttendanceReportCalculator.dayKey('EMP001', '2026-11-27')];
      expect(day, isNotNull);
      expect(day!.records, hasLength(2));
      expect(day.workingDurationSeconds, 28800);
      expect(day.isPresent, isTrue);
    });
  });
}
