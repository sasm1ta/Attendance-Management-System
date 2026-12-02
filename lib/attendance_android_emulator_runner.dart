import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'attendance_storage.dart';
import 'employee_storage.dart';

const _password = 'TestOnly_Attendance_2026!';
const _employeeId = 'ANDROIDTEST';
const _date = '2026-11-25';
final _results = ValueNotifier<List<String>>(['Waiting for emulator setup']);

void _record(String message) {
  _results.value = [..._results.value, 'PASS $message'];
  debugPrint('ANDROID_EMULATOR_PASS $message');
}

void _require(bool condition, String message) {
  if (!condition) throw StateError(message);
  _record(message);
}

Future<void> _expectFailure(
  Future<void> Function() operation,
  String message,
) async {
  try {
    await operation();
  } on Exception {
    _record(message);
    return;
  }
  throw StateError('$message unexpectedly succeeded');
}

Future<void> _checkIn({
  required String siteId,
  required String siteName,
  required DateTime time,
}) => AttendanceStorage.saveAttendance(
  employeeId: _employeeId,
  employeeName: 'Android Emulator Employee',
  projectSiteId: siteId,
  checkInTime: time,
  projectSiteName: siteName,
  latitude: 12.9716,
  longitude: 77.5946,
  address: 'Android emulator test address',
  accuracy: 10,
);

Future<void> _checkOut(DateTime time) => AttendanceStorage.checkOutAttendance(
  employeeId: _employeeId,
  checkOutTime: time,
  latitude: 12.9717,
  longitude: 77.5947,
  address: 'Android emulator checkout address',
  accuracy: 11,
);

Future<void> _runChecks() async {
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: 'demo-api-key',
      appId: '1:1234567890:android:demoattendance',
      messagingSenderId: '1234567890',
      projectId: 'demo-attendance',
    ),
  );
  await FirebaseAuth.instance.useAuthEmulator('10.0.2.2', 9099);
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: false,
  );
  FirebaseFirestore.instance.useFirestoreEmulator('10.0.2.2', 8080);
  _record('Firebase initialized with demo project and Android emulator hosts');

  final employee = await EmployeeStorage.loginEmployee(_employeeId, _password);
  _require(
    employee != null &&
        FirebaseAuth.instance.currentUser != null &&
        employee['authUid'] == FirebaseAuth.instance.currentUser?.uid,
    'employee login verifies the matching Auth UID',
  );

  final mismatched = await EmployeeStorage.loginEmployee(
    'MISMATCHTEST',
    _password,
  );
  _require(
    mismatched == null && FirebaseAuth.instance.currentUser == null,
    'mismatched employee authUid login is rejected',
  );

  await FirebaseAuth.instance.signInWithEmailAndPassword(
    email: EmployeeStorage.employeeEmail(_employeeId),
    password: _password,
  );
  await _expectFailure(
    () => AttendanceStorage.saveAttendance(
      employeeId: 'OTHERTEST',
      employeeName: 'Other Test Employee',
      checkInTime: DateTime(2026, 11, 25, 7),
      projectSiteName: 'Unauthorized Site',
      latitude: 12.9716,
      longitude: 77.5946,
      address: 'Test',
      accuracy: 10,
    ),
    'cross-employee check-in is rejected',
  );

  await AttendanceStorage.checkOutAttendance(
    employeeId: _employeeId,
    checkOutTime: DateTime(2026, 11, 24, 17),
    latitude: 12.9717,
    longitude: 77.5947,
    address: 'Legacy checkout test',
    accuracy: 11,
  );
  _record('legacy parent-only attendance checkout succeeds');

  await _checkIn(
    siteId: 'site-a',
    siteName: 'Android Site A',
    time: DateTime(2026, 11, 25, 8),
  );
  _record('first check-in creates a Firestore session');
  await _expectFailure(
    () => _checkIn(
      siteId: 'site-b',
      siteName: 'Android Site B',
      time: DateTime(2026, 11, 25, 9),
    ),
    'active-session lock rejects a second check-in',
  );
  await _checkOut(DateTime(2026, 11, 25, 12));
  _record('checkout closes the first session');

  await _checkIn(
    siteId: 'site-b',
    siteName: 'Android Site B',
    time: DateTime(2026, 11, 25, 13),
  );
  await _checkOut(DateTime(2026, 11, 25, 17));
  _record('same-day session at a second project site is preserved');

  await _checkIn(
    siteId: 'lunch-return',
    siteName: 'Lunch Return Site',
    time: DateTime(2026, 11, 25, 18),
  );
  await AttendanceStorage.interruptAttendance(
    employeeId: _employeeId,
    interruptedAt: DateTime(2026, 11, 25, 18, 10),
    latitude: 12.972,
    longitude: 77.595,
    accuracy: 12,
    address: 'Lunch start test',
  );
  final returnedOnTime = await AttendanceStorage.returnFromLunchBreak(
    employeeId: _employeeId,
    returnedAt: DateTime(2026, 11, 25, 18, 30),
    latitude: 12.9716,
    longitude: 77.5946,
    accuracy: 10,
    address: 'Lunch return test',
  );
  _require(returnedOnTime == true, 'on-time lunch return persists');
  await _checkOut(DateTime(2026, 11, 25, 19));

  await _checkIn(
    siteId: 'lunch-expiry',
    siteName: 'Lunch Expiry Site',
    time: DateTime(2026, 11, 25, 19, 10),
  );
  await AttendanceStorage.interruptAttendance(
    employeeId: _employeeId,
    interruptedAt: DateTime(2026, 11, 25, 19, 15),
    latitude: 12.972,
    longitude: 77.595,
    accuracy: 12,
    address: 'Lunch expiry start test',
  );
  final expired = await AttendanceStorage.expireLunchBreak(
    employeeId: _employeeId,
    now: DateTime(2026, 11, 25, 20, 15),
  );
  _require(expired, 'one-hour lunch expiry persists absence status');
  final duringExpiry = await AttendanceStorage.getAttendanceRecords();
  _require(
    duringExpiry.any(
      (record) =>
          record['projectSiteId'] == 'lunch-expiry' &&
          record['active'] == true &&
          record['checkOutTime'] == null,
    ),
    'lunch expiry does not automatically check out the session',
  );
  final returnedLate = await AttendanceStorage.returnFromLunchBreak(
    employeeId: _employeeId,
    returnedAt: DateTime(2026, 11, 25, 20, 20),
    latitude: 12.9716,
    longitude: 77.5946,
    accuracy: 10,
    address: 'Late lunch return test',
  );
  _require(returnedLate == false, 'late lunch return remains absent');
  await _checkOut(DateTime(2026, 11, 25, 20, 30));

  final records = await AttendanceStorage.getAttendanceRecords();
  final sameDaySessions = records
      .where((record) => record['date']?.toString() == _date)
      .toList();
  _require(
    sameDaySessions.length == 4 &&
        sameDaySessions.every(
          (record) =>
              record['active'] == false && record['checkOutTime'] != null,
        ),
    'four same-day sessions remain closed and preserved',
  );
  _require(
    records.any(
      (record) =>
          record['date']?.toString() == '2026-11-24' &&
          record['checkOutTime'] != null,
    ),
    'legacy parent-only history remains readable after checkout',
  );
  _record('ALL ANDROID FIREBASE METHOD CHECKS PASSED');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Android Emulator Validation')),
        body: ValueListenableBuilder<List<String>>(
          valueListenable: _results,
          builder: (context, results, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [for (final result in results) Text(result)],
          ),
        ),
      ),
    ),
  );

  try {
    await _runChecks();
  } catch (error, stackTrace) {
    _results.value = [..._results.value, 'FAIL $error'];
    debugPrint('ANDROID_EMULATOR_FAIL $error\n$stackTrace');
  }
}
