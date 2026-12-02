import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'attendance_report_calculator.dart';

class ShiftHolidayStorage {
  static FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  static Future<List<ShiftSchedule>> getShifts() async {
    if (FirebaseAuth.instance.currentUser == null) return [];
    try {
      final snapshot = await _firestore.collection('shifts').get();
      final shifts = snapshot.docs
          .map((doc) => ShiftSchedule.fromMap(doc.data(), id: doc.id))
          .where((shift) => shift.active)
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return shifts;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveShift(ShiftSchedule shift) async {
    final docId = shift.id.isNotEmpty
        ? shift.id
        : _firestore.collection('shifts').doc().id;
    final collection = _firestore.collection('shifts');

    if (shift.isDefault) {
      final existing = await collection.get();
      final batch = _firestore.batch();
      for (final doc in existing.docs) {
        if (doc.id != docId && doc.data()['isDefault'] == true) {
          batch.update(doc.reference, {
            'isDefault': false,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
      batch.set(collection.doc(docId), {
        ...shift.toMap(),
        'id': docId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await batch.commit();
      return;
    }

    await collection.doc(docId).set({
      ...shift.toMap(),
      'id': docId,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> deleteShift(String shiftId) async {
    await _firestore.collection('shifts').doc(shiftId).delete();
  }

  static Future<List<HolidayEntry>> getHolidays() async {
    if (FirebaseAuth.instance.currentUser == null) return [];
    try {
      final snapshot = await _firestore.collection('holidays').get();
      final holidays = snapshot.docs
          .map((doc) => HolidayEntry.fromMap(doc.data(), id: doc.id))
          .where((holiday) => holiday.active && holiday.date.isNotEmpty)
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      return holidays;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveHoliday(HolidayEntry holiday) async {
    final docId = holiday.id.isNotEmpty ? holiday.id : holiday.date;
    await _firestore.collection('holidays').doc(docId).set({
      ...holiday.toMap(),
      'id': docId,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> deleteHoliday(String holidayId) async {
    await _firestore.collection('holidays').doc(holidayId).delete();
  }

  static Future<void> assignEmployeeShift({
    required String employeeId,
    String? shiftId,
    String? shiftName,
  }) async {
    final normalizedId = employeeId.trim().toUpperCase();
    final ref = _firestore.collection('employees').doc(normalizedId);
    if (shiftId == null || shiftId.trim().isEmpty) {
      await ref.update({
        'shiftId': FieldValue.delete(),
        'shiftName': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.set({
        'shiftId': shiftId.trim(),
        if (shiftName != null && shiftName.trim().isNotEmpty)
          'shiftName': shiftName.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  static Future<Map<String, dynamic>?> getEmployeeProfile(
    String employeeId,
  ) async {
    if (FirebaseAuth.instance.currentUser == null) return null;
    try {
      final doc = await _firestore
          .collection('employees')
          .doc(employeeId.trim().toUpperCase())
          .get();
      return doc.data();
    } catch (_) {
      return null;
    }
  }
}
