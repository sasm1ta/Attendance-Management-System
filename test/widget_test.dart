//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:attendance_management/attendance_storage.dart';
import 'package:attendance_management/main.dart';

void main() {
  test('Location ping interval is 15 minutes', () {
    expect(attendanceLocationPingInterval, const Duration(minutes: 15));
  });

  test('Attendance session activity respects checkout and lunch states', () {
    expect(
      AttendanceStorage.isActiveSession({
        'checkInTime': '2026-11-25T08:00:00.000',
        'checkOutTime': null,
        'status': 'Lunch Break',
      }),
      isTrue,
    );
    expect(
      AttendanceStorage.isActiveSession({
        'active': true,
        'checkInTime': '2026-11-25T08:00:00.000',
        'checkOutTime': '2026-11-25T17:00:00.000',
        'status': 'Completed',
      }),
      isFalse,
    );
    expect(
      AttendanceStorage.isActiveSession({
        'checkInTime': '2026-11-25T08:00:00.000',
        'checkOutTime': null,
        'status': 'Absent',
      }),
      isTrue,
    );
  });

  testWidgets('Login screen renders', (WidgetTester tester) async {
    await tester.pumpWidget(const AttendanceApp());

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
