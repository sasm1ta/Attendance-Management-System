import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:attendance_management/attendance_monitor.dart';
import 'package:attendance_management/attendance_report_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'summarizes multiple sessions once and totals closed session duration',
    () {
      final summaries = AttendanceReportCalculator.summarize([
        {
          'employeeId': 'EMP201',
          'date': '2026-11-25',
          'checkInTime': '2026-11-25T08:00:00',
          'checkOutTime': '2026-11-25T12:00:00',
          'workingDurationSeconds': 14400,
          'status': 'Completed',
        },
        {
          'employeeId': 'EMP201',
          'date': '2026-11-25',
          'checkInTime': '2026-11-25T13:00:00',
          'checkOutTime': '2026-11-25T17:00:00',
          'workingDuration': '4h 0m',
          'status': 'Completed',
        },
        {
          'employeeId': 'EMP201',
          'date': '2026-11-26',
          'checkInTime': '2026-11-26T08:00:00',
          'checkOutTime': null,
          'workingDurationSeconds': 3600,
          'status': 'Present',
        },
      ]);

      final day =
          summaries[AttendanceReportCalculator.dayKey('EMP201', '2026-11-25')];
      final openSessionDay =
          summaries[AttendanceReportCalculator.dayKey('EMP201', '2026-11-26')];

      expect(day, isNotNull);
      expect(day!.records, hasLength(2));
      expect(day.isPresent, isTrue);
      expect(day.isAbsent, isFalse);
      expect(day.workingDurationSeconds, 28800);
      expect(openSessionDay!.workingDurationSeconds, 0);
      expect(summaries, hasLength(2));
    },
  );

  test('lunch absence overrides same-day present sessions', () {
    final summaries = AttendanceReportCalculator.summarize([
      {
        'employeeId': 'EMP202',
        'date': '2026-11-25',
        'checkInTime': '2026-11-25T08:00:00',
        'checkOutTime': '2026-11-25T12:00:00',
        'workingDurationSeconds': 14400,
        'status': 'Completed',
        'dayStatus': 'Absent',
        'dayAbsentForLunch': true,
      },
    ]);

    final day =
        summaries[AttendanceReportCalculator.dayKey('EMP202', '2026-11-25')];

    expect(day!.isAbsent, isTrue);
    expect(day.isPresent, isFalse);
  });

  test('does not infer absence on dates without attendance records', () {
    final summaries = AttendanceReportCalculator.summarize([
      {
        'employeeId': 'EMP203',
        'date': '2026-11-25',
        'checkInTime': '2026-11-25T08:00:00',
        'status': 'Present',
      },
    ]);

    expect(summaries, hasLength(1));
    expect(
      summaries.containsKey(
        AttendanceReportCalculator.dayKey('EMP203', '2026-11-26'),
      ),
      isFalse,
    );
  });

  test('supports legacy Firestore timestamps when summing a session', () {
    final summaries = AttendanceReportCalculator.summarize([
      {
        'employeeId': 'EMP204',
        'date': Timestamp.fromDate(DateTime(2026, 11, 25)),
        'checkInTime': Timestamp.fromDate(DateTime(2026, 11, 25, 8)),
        'checkOutTime': Timestamp.fromDate(DateTime(2026, 11, 25, 9)),
        'status': 'Completed',
      },
    ]);

    final day =
        summaries[AttendanceReportCalculator.dayKey('EMP204', '2026-11-25')];

    expect(day, isNotNull);
    expect(day!.workingDurationSeconds, 3600);
    expect(day.isPresent, isTrue);
  });

  test('evaluates scheduled working days, holidays, week-offs, and absences', () {
    const shift = ShiftSchedule(
      id: 'general',
      name: 'General Shift',
      startTime: '09:00',
      endTime: '18:00',
      workingDays: {1, 2, 3, 4, 5}, // Mon-Fri
      effectiveFrom: '2026-11-23',
      isDefault: true,
    );
    const holidays = [
      HolidayEntry(
        id: '2026-11-26',
        date: '2026-11-26',
        name: 'Company Foundation Day',
      ),
    ];

    // Week Mon Nov 23 .. Sun Nov 29, with today = Thu Nov 26:
    // Mon 23: Present (2 sessions totaling 8h)
    // Tue 24: No record -> Absent (scheduled workday <= today)
    // Wed 25: Lunch expired -> Absent (scheduled workday <= today)
    // Thu 26: Holiday -> Holiday (NOT absent)
    // Fri 27: Future -> Upcoming (NOT absent)
    // Sat 28, Sun 29: Future -> Upcoming
    final report = AttendanceReportCalculator.evaluateEmployeeSchedule(
      employeeId: 'EMP300',
      records: [
        {
          'employeeId': 'EMP300',
          'date': '2026-11-23',
          'checkInTime': '2026-11-23T09:00:00',
          'checkOutTime': '2026-11-23T13:00:00',
          'workingDurationSeconds': 14400,
          'status': 'Completed',
        },
        {
          'employeeId': 'EMP300',
          'date': '2026-11-23',
          'checkInTime': '2026-11-23T14:00:00',
          'checkOutTime': '2026-11-23T18:00:00',
          'workingDurationSeconds': 14400,
          'status': 'Completed',
        },
        {
          'employeeId': 'EMP300',
          'date': '2026-11-25',
          'checkInTime': '2026-11-25T09:00:00',
          'checkOutTime': '2026-11-25T15:00:00',
          'workingDurationSeconds': 21600,
          'status': 'Absent',
          'dayStatus': 'Absent',
          'dayAbsentForLunch': true,
        },
      ],
      startDate: DateTime(2026, 11, 23),
      endDate: DateTime(2026, 11, 29),
      shift: shift,
      holidays: holidays,
      today: DateTime(2026, 11, 26),
    );

    expect(report.scheduledWorkingDays, 3); // Mon 23, Tue 24, Wed 25
    expect(report.presentDays, 1);
    expect(report.absentDays, 2); // Tue 24 + Wed 25
    expect(report.holidayDays, 1); // Thu 26
    expect(report.totalWorkingDurationSeconds, 28800);
    expect(report.days[0].status, ScheduledDayStatus.present);
    expect(report.days[1].status, ScheduledDayStatus.absent);
    expect(report.days[2].status, ScheduledDayStatus.absent);
    expect(report.days[3].status, ScheduledDayStatus.holiday);
    expect(report.days[4].status, ScheduledDayStatus.upcoming);
  });

  test('handles week-offs and effectiveFrom without false absences', () {
    const shift = ShiftSchedule(
      id: 'general',
      name: 'General Shift',
      startTime: '09:00',
      endTime: '18:00',
      workingDays: {1, 2, 3, 4, 5},
      effectiveFrom: '2026-11-23',
    );

    final report = AttendanceReportCalculator.evaluateEmployeeSchedule(
      employeeId: 'EMP301',
      records: const [],
      startDate: DateTime(2026, 11, 20), // Fri before effectiveFrom
      endDate: DateTime(2026, 11, 22), // Sat 21, Sun 22
      shift: shift,
      today: DateTime(2026, 11, 26),
    );

    expect(report.scheduledWorkingDays, 0);
    expect(report.absentDays, 0);
    expect(report.days[0].status, ScheduledDayStatus.unscheduled);
  });

  test('resolves employee assigned shift over default shift', () {
    const defaultShift = ShiftSchedule(
      id: 'default',
      name: 'Default',
      startTime: '09:00',
      endTime: '18:00',
      workingDays: {1, 2, 3, 4, 5},
      isDefault: true,
    );
    const customShift = ShiftSchedule(
      id: 'night',
      name: 'Night',
      startTime: '20:00',
      endTime: '05:00',
      workingDays: {1, 2, 3, 4, 5, 6},
    );

    expect(
      AttendanceReportCalculator.resolveShiftForEmployee(
        employee: {'employeeId': 'E1', 'shiftId': 'night'},
        shifts: [defaultShift, customShift],
      )?.id,
      'night',
    );
    expect(
      AttendanceReportCalculator.resolveShiftForEmployee(
        employee: {'employeeId': 'E2'},
        shifts: [defaultShift, customShift],
      )?.id,
      'default',
    );
  });

  test('geofence, nearest site, and accuracy helpers work accurately', () {
    expect(AttendanceMonitor.isAccuracyAcceptable(100.0), isTrue);
    expect(AttendanceMonitor.isAccuracyAcceptable(250.0), isTrue);
    expect(AttendanceMonitor.isAccuracyAcceptable(-1), isFalse);

    final sites = [
      {
        'id': 'site-a',
        'name': 'Site A',
        'lat1': 13.0000,
        'lng1': 80.0000,
        'lat2': 13.0020,
        'lng2': 80.0020,
      },
      {
        'id': 'site-b',
        'name': 'Site B',
        'lat1': 13.1000,
        'lng1': 80.1000,
        'lat2': 13.1020,
        'lng2': 80.1020,
      },
    ];

    expect(
      AttendanceMonitor.isPositionInsideAnySite(13.0010, 80.0010, sites),
      isTrue,
    );
    expect(
      AttendanceMonitor.isPositionInsideAnySite(13.0500, 80.0500, sites),
      isFalse,
    );

    final nearestToB = AttendanceMonitor.findNearestSite(13.1010, 80.1010, sites);
    expect(nearestToB, isNotNull);
    expect(nearestToB!.site['id'], 'site-b');
    expect(nearestToB.isInside, isTrue);
    expect(nearestToB.distanceMeters, 0.0);
  });
}
