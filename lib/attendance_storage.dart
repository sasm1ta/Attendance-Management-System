import 'package:flutter/foundation.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AttendanceStorage {
  static String _attendanceId(String employeeId, String date) =>
      '${employeeId.trim().toUpperCase()}_$date';

  static String _ownedAttendanceId(
    String employeeId,
    String date,
    String uid,
  ) => '${employeeId.trim().toUpperCase()}_${uid}_$date';

  static String _dateFrom(DateTime value) =>
      '${value.year}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  static String _activeLockId(String uid) => '__attendance_lock__$uid';

  static bool isActiveSession(Map<String, dynamic> record) {
    if (record['checkOutTime'] != null) return false;
    if (record['active'] == true) return true;
    if (record['checkInTime'] == null) {
      return false;
    }

    return const {
      'Present',
      'Interrupted',
      'Lunch Break',
      'Absent',
    }.contains(record['status']?.toString());
  }

  static DateTime? _dateTimeFrom(Object? value) {
    if (value is Timestamp) return value.toDate();
    return DateTime.tryParse(value?.toString() ?? '');
  }

  static String? _nonEmptyString(Object? value) {
    final text = value?.toString();
    return text == null || text.isEmpty ? null : text;
  }

  static void _validateEmployeeOwnership({
    required Map<String, dynamic>? employee,
    required String employeeId,
    required String uid,
  }) {
    final normalizedInputId = employeeId.trim().toUpperCase();
    final docEmployeeId = employee?['employeeId']?.toString().trim().toUpperCase();
    final docAuthUid = employee?['authUid']?.toString().trim();

    final matchesId = (docEmployeeId == null || docEmployeeId.isEmpty) ||
        (docEmployeeId == normalizedInputId);
    final matchesUid = docAuthUid != null && docAuthUid.isNotEmpty && docAuthUid == uid;

    if (employee == null ||
        employee['active'] == false ||
        !matchesId ||
        !matchesUid) {
      throw Exception(
        'The signed-in Firebase account is not the active owner of employee '
        '$employeeId.',
      );
    }
  }

  static DocumentReference<Map<String, dynamic>> _employeeRef(
    FirebaseFirestore firestore,
    String employeeId,
  ) => firestore.collection('employees').doc(employeeId);

  static DocumentReference<Map<String, dynamic>> _lockRef(
    FirebaseFirestore firestore,
    String uid,
  ) => firestore.collection('attendance').doc(_activeLockId(uid));

  static bool _isOpenLegacyRecord(Map<String, dynamic> record) {
    if (_nonEmptyString(record['activeSessionId']) != null) return true;
    if (record.containsKey('active') && record['active'] == false) {
      return false;
    }
    return isActiveSession(record);
  }

  static Future<bool> _isAdmin() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('admins')
          .doc(uid)
          .get();

      final data = doc.data();
      return doc.exists && data?['role'] == 'admin' && data?['active'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<String> _resolveAttendanceParentId({
    required FirebaseFirestore firestore,
    required String employeeId,
    required String date,
    required String uid,
  }) async {
    final snapshot = await firestore
        .collection('attendance')
        .where('ownerUid', isEqualTo: uid)
        .get();
    final matches = snapshot.docs.where((doc) {
      final data = doc.data();
      return data['recordType'] != 'attendanceLock' &&
          data['employeeId']?.toString().trim().toUpperCase() == employeeId &&
          data['date']?.toString() == date;
    }).toList();

    if (matches.length > 1) {
      final canonicalId = _attendanceId(employeeId, date);
      final canonical = matches.where((doc) => doc.id == canonicalId).toList();
      if (canonical.length == 1) return canonical.single.id;
      throw Exception(
        'Multiple Firestore attendance parents exist for employee '
        '$employeeId on $date. No record was changed.',
      );
    }

    return matches.isEmpty
        ? _ownedAttendanceId(employeeId, date, uid)
        : matches.single.id;
  }

  static Future<void> _ensureAttendanceParent({
    required FirebaseFirestore firestore,
    required DocumentReference<Map<String, dynamic>> parentRef,
    required String employeeId,
    required String employeeName,
    required String date,
    required String uid,
  }) async {
    await parentRef.set({
      'recordType': 'attendanceDay',
      'schemaVersion': 2,
      'employeeId': employeeId,
      'employeeName': employeeName,
      'ownerUid': uid,
      'date': date,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _getOwnedAttendanceParents(FirebaseFirestore firestore, String uid) async {
    final snapshot = await firestore
        .collection('attendance')
        .where('ownerUid', isEqualTo: uid)
        .get();
    return snapshot.docs
        .where((doc) => doc.data()['recordType'] != 'attendanceLock')
        .toList();
  }

  // CHECK-IN
  static Future<void> saveAttendance({
    required String employeeId,
    required String employeeName,
    String? designation,
    String? projectSiteId,
    required DateTime checkInTime,
    required String projectSiteName,
    required double latitude,
    required double longitude,
    required String address,
    required double accuracy,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw Exception('Sign in before checking in.');
    }

    final firestore = FirebaseFirestore.instance;
    final normalizedEmployeeId = employeeId.trim().toUpperCase();
    final date = _dateFrom(checkInTime);
    final employeeRef = _employeeRef(firestore, normalizedEmployeeId);
    final employeeSnapshot = await employeeRef.get();
    _validateEmployeeOwnership(
      employee: employeeSnapshot.data(),
      employeeId: normalizedEmployeeId,
      uid: uid,
    );

    final parentId = await _resolveAttendanceParentId(
      firestore: firestore,
      employeeId: normalizedEmployeeId,
      date: date,
      uid: uid,
    );
    final parentRef = firestore.collection('attendance').doc(parentId);
    await _ensureAttendanceParent(
      firestore: firestore,
      parentRef: parentRef,
      employeeId: normalizedEmployeeId,
      employeeName: employeeName,
      date: date,
      uid: uid,
    );
    final lockRef = _lockRef(firestore, uid);
    await lockRef.set({
      'recordType': 'attendanceLock',
      'employeeId': normalizedEmployeeId,
      'ownerUid': uid,
    }, SetOptions(merge: true));

    final ownedParents = await _getOwnedAttendanceParents(firestore, uid);
    for (final parent in ownedParents) {
      if (parent.id == parentId) continue;
      final data = parent.data();
      if (data['employeeId']?.toString().trim().toUpperCase() ==
              normalizedEmployeeId &&
          _isOpenLegacyRecord(data)) {
        final activeSite =
            data['projectSiteName']?.toString() ?? 'a previous project site';
        throw Exception(
          'An attendance session is still active at $activeSite. '
          'Please check out before checking in at another site.',
        );
      }
    }

    final sessionRef = parentRef.collection('sessions').doc();
    final sessionId = sessionRef.id;
    final session = <String, dynamic>{
      'employeeId': normalizedEmployeeId,
      'employeeName': employeeName,
      if (designation != null && designation.trim().isNotEmpty)
        'designation': designation.trim(),
      'ownerUid': uid,
      'date': date,
      'sessionId': sessionId,
      'active': true,
      'checkInTime': checkInTime.toIso8601String(),
      if (projectSiteId != null && projectSiteId.isNotEmpty)
        'projectSiteId': projectSiteId,
      'projectSiteName': projectSiteName,
      'checkInLatitude': latitude,
      'checkInLongitude': longitude,
      'checkInAddress': address,
      'checkInAccuracy': accuracy,
      'checkOutTime': null,
      'checkOutLatitude': null,
      'checkOutLongitude': null,
      'checkOutAddress': null,
      'checkOutAccuracy': null,
      'workingDuration': null,
      'status': 'Present',
      'interruptedAt': null,
      'lunchBreakStatus': null,
      'lunchBreakStartedAt': null,
      'lunchBreakDeadlineAt': null,
      'lunchBreakReturnedAt': null,
    };

    await firestore.runTransaction((transaction) async {
      final employeeDoc = await transaction.get(employeeRef);
      final parentDoc = await transaction.get(parentRef);
      final lockDoc = await transaction.get(lockRef);
      final sessionDoc = await transaction.get(sessionRef);

      _validateEmployeeOwnership(
        employee: employeeDoc.data(),
        employeeId: normalizedEmployeeId,
        uid: uid,
      );
      if (!parentDoc.exists ||
          parentDoc.data()?['ownerUid'] != uid ||
          parentDoc.data()?['employeeId']?.toString().trim().toUpperCase() !=
              normalizedEmployeeId) {
        throw Exception('Attendance parent ownership could not be verified.');
      }
      if (sessionDoc.exists) {
        throw Exception('A duplicate attendance session was detected.');
      }

      final lock = lockDoc.data();
      if (lock?['employeeId']?.toString().trim().toUpperCase() !=
              normalizedEmployeeId ||
          lock?['ownerUid'] != uid) {
        throw Exception('Attendance lock ownership could not be verified.');
      }
      if (_nonEmptyString(lock?['activeSessionId']) != null) {
        final activeSite =
            lock?['projectSiteName']?.toString() ?? 'a previous project site';
        throw Exception(
          'An attendance session is still active at $activeSite. '
          'Please check out before checking in at another site.',
        );
      }

      final parent = parentDoc.data()!;
      if (_isOpenLegacyRecord(parent)) {
        throw Exception(
          'An attendance session is already active for today. '
          'Check it out before starting another session.',
        );
      }

      final now = FieldValue.serverTimestamp();
      transaction.set(sessionRef, session);
      transaction.set(parentRef, {
        'recordType': 'attendanceDay',
        'schemaVersion': 2,
        'employeeId': normalizedEmployeeId,
        'employeeName': employeeName,
        'ownerUid': uid,
        'date': date,
        'active': true,
        'activeSessionId': sessionId,
        'lastSessionId': sessionId,
        'dayStatus': parent['dayAbsentForLunch'] == true ? 'Absent' : 'Present',
        'updatedAt': now,
      }, SetOptions(merge: true));
      transaction.set(lockRef, {
        'recordType': 'attendanceLock',
        'employeeId': normalizedEmployeeId,
        'ownerUid': uid,
        'active': true,
        'activeAttendanceId': parentId,
        'activeSessionId': sessionId,
        'activeSessionIsLegacy': false,
        'projectSiteId': projectSiteId,
        'projectSiteName': projectSiteName,
        'updatedAt': now,
      }, SetOptions(merge: true));
    });
  }

  static Future<Map<String, dynamic>?> _findActiveSession({
    required FirebaseFirestore firestore,
    required String employeeId,
    required String uid,
  }) async {
    final employeeRef = _employeeRef(firestore, employeeId);
    DocumentSnapshot<Map<String, dynamic>> employeeSnapshot =
        await employeeRef.get();
    if (!employeeSnapshot.exists) {
      try {
        final query = await firestore
            .collection('employees')
            .where('authUid', isEqualTo: uid)
            .limit(1)
            .get();
        if (query.docs.isNotEmpty) {
          employeeSnapshot = query.docs.first;
        }
      } catch (_) {}
    }
    _validateEmployeeOwnership(
      employee: employeeSnapshot.data(),
      employeeId: employeeId,
      uid: uid,
    );

    final lockRef = _lockRef(firestore, uid);
    await lockRef.set({
      'recordType': 'attendanceLock',
      'employeeId': employeeId,
      'ownerUid': uid,
    }, SetOptions(merge: true));
    final lockSnapshot = await lockRef.get();
    final lock = lockSnapshot.data();
    if (lock?['employeeId']?.toString().trim().toUpperCase() != employeeId ||
        lock?['ownerUid'] != uid) {
      throw Exception('Attendance lock ownership could not be verified.');
    }

    final lockedSessionId = _nonEmptyString(lock?['activeSessionId']);
    if (lockedSessionId != null) {
      final attendanceId = _nonEmptyString(lock?['activeAttendanceId']);
      if (attendanceId == null) {
        throw Exception(
          'The active attendance lock is incomplete. No record was changed.',
        );
      }

      final parentRef = firestore.collection('attendance').doc(attendanceId);
      if (lock?['activeSessionIsLegacy'] == true) {
        final parentSnapshot = await parentRef.get();
        if (!parentSnapshot.exists ||
            parentSnapshot.data()?['ownerUid'] != uid ||
            parentSnapshot
                    .data()?['employeeId']
                    ?.toString()
                    .trim()
                    .toUpperCase() !=
                employeeId) {
          throw Exception(
            'The active legacy attendance parent could not be verified.',
          );
        }
        return {
          'parentRef': parentRef,
          'sessionRef': null,
          'record': Map<String, dynamic>.from(parentSnapshot.data()!),
          'sessionId': lockedSessionId,
          'lockClaimed': true,
        };
      }

      final sessionRef = parentRef.collection('sessions').doc(lockedSessionId);
      final parentSnapshot = await parentRef.get();
      final sessionSnapshot = await sessionRef.get();
      if (!parentSnapshot.exists || !sessionSnapshot.exists) {
        throw Exception(
          'The active attendance session referenced by Firestore is missing.',
        );
      }
      if (parentSnapshot.data()?['ownerUid'] != uid ||
          parentSnapshot
                  .data()?['employeeId']
                  ?.toString()
                  .trim()
                  .toUpperCase() !=
              employeeId ||
          sessionSnapshot
                  .data()?['employeeId']
                  ?.toString()
                  .trim()
                  .toUpperCase() !=
              employeeId) {
        throw Exception('Active attendance ownership could not be verified.');
      }

      return {
        'parentRef': parentRef,
        'sessionRef': sessionRef,
        'record': Map<String, dynamic>.from(sessionSnapshot.data()!),
        'sessionId': lockedSessionId,
        'lockClaimed': true,
      };
    }

    if (lock?['active'] == true) {
      throw Exception(
        'The active attendance lock is incomplete. No record was changed.',
      );
    }

    final parents = await _getOwnedAttendanceParents(firestore, uid);
    final candidates = <Map<String, dynamic>>[];
    for (final parent in parents) {
      final data = parent.data();
      if (data['employeeId']?.toString().trim().toUpperCase() != employeeId ||
          !_isOpenLegacyRecord(data)) {
        continue;
      }

      final parentRef = parent.reference;
      final sessionId =
          _nonEmptyString(data['activeSessionId']) ??
          _nonEmptyString(data['sessionId']);
      if (sessionId != null) {
        final sessionRef = parentRef.collection('sessions').doc(sessionId);
        final sessionSnapshot = await sessionRef.get();
        if (sessionSnapshot.exists) {
          candidates.add({
            'parentRef': parentRef,
            'sessionRef': sessionRef,
            'record': Map<String, dynamic>.from(sessionSnapshot.data()!),
            'sessionId': sessionId,
            'lockClaimed': false,
          });
          continue;
        }
      }

      candidates.add({
        'parentRef': parentRef,
        'sessionRef': null,
        'record': Map<String, dynamic>.from(data),
        'sessionId': sessionId ?? 'legacy_${parent.id}',
        'lockClaimed': false,
      });
    }

    if (candidates.length > 1) {
      throw Exception(
        'Multiple active Firestore attendance sessions were found. '
        'No session was checked out.',
      );
    }
    return candidates.isEmpty ? null : candidates.single;
  }

  // CHECK-OUT
  static Future<void> checkOutAttendance({
    required String employeeId,
    required DateTime checkOutTime,
    required double latitude,
    required double longitude,
    required String address,
    required double accuracy,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Sign in before checking out.');

    final firestore = FirebaseFirestore.instance;
    final normalizedEmployeeId = employeeId.trim().toUpperCase();
    final active = await _findActiveSession(
      firestore: firestore,
      employeeId: normalizedEmployeeId,
      uid: uid,
    );
    if (active == null) {
      throw Exception('No active Firestore attendance session was found.');
    }

    final employeeRef = _employeeRef(firestore, normalizedEmployeeId);
    final lockRef = _lockRef(firestore, uid);
    final parentRef =
        active['parentRef'] as DocumentReference<Map<String, dynamic>>;
    final sessionRef =
        active['sessionRef'] as DocumentReference<Map<String, dynamic>>?;
    final sessionId = active['sessionId'] as String?;

    await firestore.runTransaction((transaction) async {
      final employeeDoc = await transaction.get(employeeRef);
      final parentDoc = await transaction.get(parentRef);
      final lockDoc = await transaction.get(lockRef);
      final sessionDoc = sessionRef == null
          ? null
          : await transaction.get(sessionRef);

      _validateEmployeeOwnership(
        employee: employeeDoc.data(),
        employeeId: normalizedEmployeeId,
        uid: uid,
      );

      final parent = parentDoc.data();
      final lock = lockDoc.data();
      if (!parentDoc.exists ||
          parent?['ownerUid'] != uid ||
          parent?['employeeId']?.toString().trim().toUpperCase() !=
              normalizedEmployeeId) {
        throw Exception('Attendance parent ownership could not be verified.');
      }
      if (lock?['ownerUid'] != uid ||
          lock?['employeeId']?.toString().trim().toUpperCase() !=
              normalizedEmployeeId) {
        throw Exception('Attendance lock ownership could not be verified.');
      }
      final currentLockSession = _nonEmptyString(lock?['activeSessionId']);
      if (currentLockSession != null && currentLockSession != sessionId) {
        throw Exception(
          'The active session changed before checkout. Reload attendance and try again.',
        );
      }
      if (sessionRef != null && (sessionDoc == null || !sessionDoc.exists)) {
        throw Exception('The active attendance session no longer exists.');
      }

      final source = sessionDoc?.data() ?? parent!;
      if (source['checkOutTime'] != null || !isActiveSession(source)) {
        throw Exception(
          'This attendance session has already been checked out.',
        );
      }

      final savedCheckIn = _dateTimeFrom(source['checkInTime']);
      if (savedCheckIn == null) {
        throw Exception('The active session has no valid check-in time.');
      }
      final duration = checkOutTime.difference(savedCheckIn);
      if (duration.isNegative) {
        throw Exception('Invalid check-out time.');
      }

      final hours = duration.inHours;
      final minutes = duration.inMinutes.remainder(60);
      final status = source['status']?.toString() == 'Absent'
          ? 'Absent'
          : 'Completed';
      final dayAbsentForLunch =
          parent?['dayAbsentForLunch'] == true || status == 'Absent';
      final checkout = <String, dynamic>{
        'checkOutTime': checkOutTime.toIso8601String(),
        'checkOutLatitude': latitude,
        'checkOutLongitude': longitude,
        'checkOutAddress': address,
        'checkOutAccuracy': accuracy,
        'workingDuration': '${hours}h ${minutes}m',
        'workingDurationSeconds': duration.inSeconds,
        'status': status,
        'active': false,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (sessionRef != null) {
        transaction.set(sessionRef, checkout, SetOptions(merge: true));
      }
      transaction.set(parentRef, {
        if (sessionRef == null) ...checkout,
        'active': false,
        'activeSessionId': null,
        'lastSessionId': sessionId ?? 'legacy_${parentRef.id}',
        'dayStatus': dayAbsentForLunch ? 'Absent' : status,
        'dayAbsentForLunch': dayAbsentForLunch,
        'lastCheckOutTime': checkOutTime.toIso8601String(),
        'lastWorkingDuration': '${hours}h ${minutes}m',
        'lastWorkingDurationSeconds': duration.inSeconds,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      transaction.set(lockRef, {
        'active': false,
        'activeAttendanceId': null,
        'activeSessionId': null,
        'activeSessionIsLegacy': false,
        'projectSiteName': null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  // INTERRUPTED ATTENDANCE
  static Future<void> interruptAttendance({
    required String employeeId,
    required DateTime interruptedAt,
    String status = 'Interrupted',
    double? latitude,
    double? longitude,
    double? accuracy,
    String? address,
  }) async {
    final now = interruptedAt;
    await _updateActiveSession(
      employeeId: employeeId.trim().toUpperCase(),
      update: (record) {
        if (record['status']?.toString() != 'Present') return null;
        final startLocation = <String, dynamic>{
          'latitude': latitude,
          'longitude': longitude,
          'accuracy': accuracy,
          'address': address,
          'capturedAt': now.toIso8601String(),
        }..removeWhere((key, value) => value == null);
        return {
          'status': status,
          'interruptedAt': now.toIso8601String(),
          'lunchBreakStatus': 'active',
          'lunchBreakStartedAt': now.toIso8601String(),
          'lunchBreakDeadlineAt': now
              .add(const Duration(hours: 1))
              .toIso8601String(),
          'lunchBreakStartLocation': startLocation,
        };
      },
    );
  }

  static Future<bool> expireLunchBreak({
    required String employeeId,
    DateTime? now,
  }) async {
    final currentTime = now ?? DateTime.now();
    final result = await _updateActiveSession(
      employeeId: employeeId.trim().toUpperCase(),
      update: (record) {
        if (record['lunchBreakStatus']?.toString() != 'active') return null;
        final deadline = _dateTimeFrom(record['lunchBreakDeadlineAt']);
        if (deadline == null || currentTime.isBefore(deadline)) return null;
        return {
          'status': 'Absent',
          'lunchBreakStatus': 'expired',
          'lunchBreakExpiredAt': currentTime.toIso8601String(),
        };
      },
    );
    return result != null;
  }

  static Future<bool?> returnFromLunchBreak({
    required String employeeId,
    required DateTime returnedAt,
    required double latitude,
    required double longitude,
    required double accuracy,
    required String address,
  }) async {
    final result = await _updateActiveSession(
      employeeId: employeeId.trim().toUpperCase(),
      update: (record) {
        final lunchStatus = record['lunchBreakStatus']?.toString();
        if (lunchStatus != 'active' && lunchStatus != 'expired') return null;

        final deadline = _dateTimeFrom(record['lunchBreakDeadlineAt']);
        final returnedOnTime =
            lunchStatus == 'active' &&
            deadline != null &&
            !returnedAt.isAfter(deadline);
        return {
          'status': returnedOnTime ? 'Present' : 'Absent',
          'lunchBreakStatus': returnedOnTime ? 'returned' : 'returnedLate',
          'lunchBreakReturnedAt': returnedAt.toIso8601String(),
          'lunchBreakReturnLocation': {
            'latitude': latitude,
            'longitude': longitude,
            'accuracy': accuracy,
            'address': address,
            'capturedAt': returnedAt.toIso8601String(),
          },
        };
      },
    );
    if (result == null) return null;
    return result['status']?.toString() == 'Present';
  }

  static Future<Map<String, dynamic>?> _updateActiveSession({
    required String employeeId,
    required Map<String, dynamic>? Function(Map<String, dynamic> record) update,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Sign in before updating attendance.');

    final firestore = FirebaseFirestore.instance;
    final active = await _findActiveSession(
      firestore: firestore,
      employeeId: employeeId,
      uid: uid,
    );
    if (active == null) return null;

    final employeeRef = _employeeRef(firestore, employeeId);
    final parentRef =
        active['parentRef'] as DocumentReference<Map<String, dynamic>>;
    final sessionRef =
        active['sessionRef'] as DocumentReference<Map<String, dynamic>>?;
    final sessionId = active['sessionId'] as String?;
    final lockRef = _lockRef(firestore, uid);

    return firestore.runTransaction((transaction) async {
      final employeeDoc = await transaction.get(employeeRef);
      final parentDoc = await transaction.get(parentRef);
      final lockDoc = await transaction.get(lockRef);
      final sessionDoc = sessionRef == null
          ? null
          : await transaction.get(sessionRef);

      _validateEmployeeOwnership(
        employee: employeeDoc.data(),
        employeeId: employeeId,
        uid: uid,
      );
      final parent = parentDoc.data();
      final lock = lockDoc.data();
      if (!parentDoc.exists ||
          parent?['ownerUid'] != uid ||
          parent?['employeeId']?.toString().trim().toUpperCase() !=
              employeeId ||
          lock?['ownerUid'] != uid ||
          lock?['employeeId']?.toString().trim().toUpperCase() != employeeId) {
        throw Exception('Active attendance ownership could not be verified.');
      }

      final lockedSessionId = _nonEmptyString(lock?['activeSessionId']);
      if (lockedSessionId != null && lockedSessionId != sessionId) {
        throw Exception(
          'The active session changed. Reload attendance and try again.',
        );
      }
      if (sessionRef != null && (sessionDoc == null || !sessionDoc.exists)) {
        throw Exception('The active attendance session no longer exists.');
      }

      final current = Map<String, dynamic>.from(sessionDoc?.data() ?? parent!);
      if (current['checkOutTime'] != null || !isActiveSession(current)) {
        throw Exception('This attendance session is already checked out.');
      }
      final fields = update(current);
      if (fields == null) return null;

      final updatedAt = FieldValue.serverTimestamp();
      if (sessionRef != null) {
        transaction.set(sessionRef, {
          ...fields,
          'updatedAt': updatedAt,
        }, SetOptions(merge: true));
      }
      final parentLunchFields = <String, dynamic>{
        'interruptedAt': fields['interruptedAt'],
        'lunchBreakStatus': fields['lunchBreakStatus'],
        'lunchBreakStartedAt': fields['lunchBreakStartedAt'],
        'lunchBreakDeadlineAt': fields['lunchBreakDeadlineAt'],
        'lunchBreakReturnedAt': fields['lunchBreakReturnedAt'],
        'lunchBreakExpiredAt': fields['lunchBreakExpiredAt'],
        'lunchBreakStartLocation': fields['lunchBreakStartLocation'],
        'lunchBreakReturnLocation': fields['lunchBreakReturnLocation'],
      }..removeWhere((key, value) => value == null);
      final lockSessionId = sessionId ?? 'legacy_${parentRef.id}';
      final dayAbsentForLunch =
          parent?['dayAbsentForLunch'] == true || fields['status'] == 'Absent';
      transaction.set(parentRef, {
        if (sessionRef == null) ...fields,
        'active': true,
        'activeSessionId': lockSessionId,
        'lastSessionId': lockSessionId,
        if (fields.containsKey('status'))
          'dayStatus': dayAbsentForLunch ? 'Absent' : fields['status'],
        if (fields['status'] == 'Absent') 'dayAbsentForLunch': true,
        ...parentLunchFields,
        'updatedAt': updatedAt,
      }, SetOptions(merge: true));
      transaction.set(lockRef, {
        'active': true,
        'activeAttendanceId': parentRef.id,
        'activeSessionId': lockSessionId,
        'activeSessionIsLegacy': sessionRef == null,
        'updatedAt': updatedAt,
      }, SetOptions(merge: true));
      return fields;
    });
  }

  // SAVE 15-MINUTE LOCATION PING
  static Future<void> saveLocationPing({
    required String employeeId,
    required DateTime capturedAt,
    required double latitude,
    required double longitude,
    required String address,
    required double accuracy,
    bool? insideRegion,
  }) async {
    final normalizedEmployeeId = employeeId.trim().toUpperCase();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Sign in before saving a location ping.');

    final firestore = FirebaseFirestore.instance;
    final active = await _findActiveSession(
      firestore: firestore,
      employeeId: normalizedEmployeeId,
      uid: uid,
    );
    if (active == null) return;

    final parentRef =
        active['parentRef'] as DocumentReference<Map<String, dynamic>>;
    final sessionId = active['sessionId'] as String?;
    final lockClaimed = active['lockClaimed'] == true;

    // Minimum interval guard: ensure at least 14 minutes between recorded pings
    // to strictly preserve 15-minute pacing and avoid 1-minute duplicate writes
    try {
      final recentPings = await parentRef
          .collection('locationHistory')
          .orderBy('timestamp', descending: true)
          .limit(1)
          .get();
      if (recentPings.docs.isNotEmpty) {
        final lastTimestamp =
            _dateTimeFrom(recentPings.docs.first.data()['timestamp']);
        if (lastTimestamp != null) {
          final elapsed = capturedAt.difference(lastTimestamp);
          if (elapsed >= Duration.zero && elapsed < const Duration(minutes: 14)) {
            debugPrint(
              'Skipping location ping for $normalizedEmployeeId: '
              'only ${elapsed.inMinutes}m elapsed since last ping at $lastTimestamp (requires 15m).',
            );
            return;
          }
        }
      }
    } catch (_) {}

    final pingId = '${capturedAt.toUtc().millisecondsSinceEpoch}_$uid';
    final pingRef = parentRef.collection('locationHistory').doc(pingId);
    final employeeRef = _employeeRef(firestore, normalizedEmployeeId);
    final lockRef = _lockRef(firestore, uid);
    final sessionRef =
        active['sessionRef'] as DocumentReference<Map<String, dynamic>>?;

    try {
      await firestore.runTransaction((transaction) async {
        final employeeDoc = await transaction.get(employeeRef);
        final parentDoc = await transaction.get(parentRef);
        final lockDoc = await transaction.get(lockRef);
        final sessionDoc = sessionRef == null
            ? null
            : await transaction.get(sessionRef);
        final pingDoc = await transaction.get(pingRef);

        _validateEmployeeOwnership(
          employee: employeeDoc.data(),
          employeeId: normalizedEmployeeId,
          uid: uid,
        );
        final lock = lockDoc.data();
        final lockSessionId = _nonEmptyString(lock?['activeSessionId']);
        final isUnclaimedSession = !lockClaimed && lockSessionId == null;
        final currentSession = sessionDoc?.data() ?? parentDoc.data();
        if (!parentDoc.exists ||
            parentDoc.data()?['ownerUid'] != uid ||
            currentSession == null ||
            !isActiveSession(currentSession) ||
            lock?['ownerUid'] != uid ||
            lock?['employeeId']?.toString().trim().toUpperCase() !=
                normalizedEmployeeId ||
            (lockSessionId != sessionId && !isUnclaimedSession)) {
          throw Exception(
            'The active attendance session changed before the location ping.',
          );
        }
        if (sessionRef != null && (sessionDoc == null || !sessionDoc.exists)) {
          throw Exception('The active attendance session no longer exists.');
        }
        if (pingDoc.exists) return;

        final record = sessionDoc?.data() ?? parentDoc.data()!;
        transaction.set(pingRef, {
          'employeeId': normalizedEmployeeId,
          'uid': uid,
          'ownerUid': uid,
          'sessionId': sessionId,
          'projectSiteId': record['projectSiteId'],
          'projectSiteName': record['projectSiteName'],
          'latitude': latitude,
          'longitude': longitude,
          'address': address,
          'accuracy': accuracy,
          'timestamp': capturedAt.toIso8601String(),
          'insideRegion': insideRegion,
        });
      });
    } on FirebaseException catch (error) {
      debugPrint(
        'Location ping Firestore write failed: code=${error.code}, '
        'operation=set, path=attendance/${parentRef.id}/locationHistory/$pingId, '
        'authUid=$uid, employeeId=$normalizedEmployeeId, ownerUid=$uid',
      );
      rethrow;
    }
  }

  static Future<List<Map<String, dynamic>>> getLocationHistory({
    required String employeeId,
    required String date,
    String? attendanceParentId,
  }) async {
    final normalized = employeeId.trim().toUpperCase();
    final normalizedDate = date.trim().split('T').first.split(' ').first;
    final firestore = FirebaseFirestore.instance;

    // 0. Direct lookup via explicit attendanceParentId if supplied
    if (attendanceParentId != null && attendanceParentId.trim().isNotEmpty) {
      try {
        final directSnapshot = await firestore
            .collection('attendance')
            .doc(attendanceParentId.trim())
            .collection('locationHistory')
            .get();
        if (directSnapshot.docs.isNotEmpty) {
          return directSnapshot.docs
              .map((doc) => Map<String, dynamic>.from(doc.data()))
              .toList()
            ..sort(
              (a, b) => (a['timestamp']?.toString() ?? '').compareTo(
                b['timestamp']?.toString() ?? '',
              ),
            );
        }
      } catch (_) {}
    }

    // 1. Try resolving through the standard owned attendance document ID
    try {
      final attendanceId =
          await _resolveOwnedAttendanceId(normalized, normalizedDate);
      final snapshot = await firestore
          .collection('attendance')
          .doc(attendanceId)
          .collection('locationHistory')
          .get();
      if (snapshot.docs.isNotEmpty) {
        return snapshot.docs
            .map((doc) => Map<String, dynamic>.from(doc.data()))
            .toList()
          ..sort(
            (a, b) => (a['timestamp']?.toString() ?? '').compareTo(
              b['timestamp']?.toString() ?? '',
            ),
          );
      }
    } catch (_) {}

    // 2. Comprehensive fallback search: scan attendance parent documents for this employee & date
    // Matches by exact employeeId, doc.id prefix/contains, and date
    try {
      final snapshot = await firestore.collection('attendance').get();

      for (final doc in snapshot.docs) {
        final data = doc.data();
        if (data['recordType'] == 'attendanceLock') continue;
        final docEmpId = data['employeeId']?.toString().trim().toUpperCase();
        final idMatches = docEmpId == normalized ||
            doc.id.toUpperCase().startsWith('${normalized}_') ||
            doc.id.toUpperCase().contains(normalized);
        if (!idMatches) continue;

        final rawDate = data['date'];
        final parsedDate = _dateTimeFrom(rawDate);
        final docDate = rawDate is Timestamp && parsedDate != null
            ? _dateFrom(parsedDate)
            : rawDate?.toString().trim().split('T').first.split(' ').first;
        if (normalizedDate.isEmpty ||
            docDate == normalizedDate ||
            doc.id.contains(normalizedDate)) {
          final pingsSnapshot =
              await doc.reference.collection('locationHistory').get();
          if (pingsSnapshot.docs.isNotEmpty) {
            return pingsSnapshot.docs
                .map((p) => Map<String, dynamic>.from(p.data()))
                .toList()
              ..sort(
                (a, b) => (a['timestamp']?.toString() ?? '').compareTo(
                  b['timestamp']?.toString() ?? '',
                ),
              );
          }
        }
      }
    } catch (_) {}

    return [];
  }

  // GET ATTENDANCE RECORDS
  static Future<List<Map<String, dynamic>>> getAttendanceRecords() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw Exception('Sign in to load Firestore attendance records.');
    }

    final firestore = FirebaseFirestore.instance;
    final isAdmin = await _isAdmin();
    if (!isAdmin) {
      final employeeSnapshot = await firestore
          .collection('employees')
          .where('authUid', isEqualTo: uid)
          .get();
      if (employeeSnapshot.docs.isEmpty) {
        throw Exception(
          'No employee document is linked to the signed-in Firebase account.',
        );
      }
    }

    final snapshot = isAdmin
        ? await firestore.collection('attendance').get()
        : await firestore
              .collection('attendance')
              .where('ownerUid', isEqualTo: uid)
              .get();
    final records = <Map<String, dynamic>>[];

    for (final parentDoc in snapshot.docs) {
      final parent = Map<String, dynamic>.from(parentDoc.data());
      if (parent['recordType'] == 'attendanceLock') continue;

      final sessionSnapshot = await parentDoc.reference
          .collection('sessions')
          .get();
      final sessionIds = <String>{};
      for (final sessionDoc in sessionSnapshot.docs) {
        final session = Map<String, dynamic>.from(sessionDoc.data());
        session['sessionId'] ??= sessionDoc.id;
        session['attendanceParentId'] = parentDoc.id;
        session['parentDocId'] = parentDoc.id;
        if (parent['dayStatus'] != null) {
          session['dayStatus'] = parent['dayStatus'];
        }
        if (parent['dayAbsentForLunch'] != null) {
          session['dayAbsentForLunch'] = parent['dayAbsentForLunch'];
        }
        sessionIds.add(sessionDoc.id);
        if (parent['sessionId']?.toString() == sessionDoc.id &&
            parent['checkOutTime'] != null) {
          session.addAll({
            'checkOutTime': parent['checkOutTime'],
            'checkOutLatitude': parent['checkOutLatitude'],
            'checkOutLongitude': parent['checkOutLongitude'],
            'checkOutAddress': parent['checkOutAddress'],
            'checkOutAccuracy': parent['checkOutAccuracy'],
            'workingDuration': parent['workingDuration'],
            'status': parent['status'] ?? 'Completed',
            'active': false,
          });
        }
        records.add(session);
      }

      final embeddedCheckIn = parent['checkInTime'];
      final embeddedSessionId = _nonEmptyString(parent['sessionId']);
      if (embeddedCheckIn != null &&
          (embeddedSessionId == null ||
              !sessionIds.contains(embeddedSessionId))) {
        parent['attendanceParentId'] = parentDoc.id;
        parent['parentDocId'] = parentDoc.id;
        records.add(parent);
      }
    }

    records.sort((a, b) {
      final aTime = _dateTimeFrom(a['checkInTime']);
      final bTime = _dateTimeFrom(b['checkInTime']);
      if (aTime == null || bTime == null) return 0;
      return aTime.compareTo(bTime);
    });
    return records;
  }

  static Future<String> _resolveOwnedAttendanceId(
    String employeeId,
    String date,
  ) async {
    final normalizedEmployeeId = employeeId.trim().toUpperCase();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Sign in to load location history.');

    final firestore = FirebaseFirestore.instance;
    final admin = await _isAdmin();
    final employeeSnapshot = await firestore
        .collection('employees')
        .doc(normalizedEmployeeId)
        .get();
    final ownerUid = employeeSnapshot.data()?['authUid']?.toString();
    if (!employeeSnapshot.exists || ownerUid == null || ownerUid.isEmpty) {
      throw Exception(
        'The employee document has no Firebase Auth UID mapping.',
      );
    }
    if (!admin && ownerUid != uid) {
      throw Exception('The signed-in account does not own this employee.');
    }

    final snapshot = await firestore
        .collection('attendance')
        .where('ownerUid', isEqualTo: ownerUid)
        .get();
    final matches = snapshot.docs.where((doc) {
      final data = doc.data();
      return data['recordType'] != 'attendanceLock' &&
          data['employeeId']?.toString().trim().toUpperCase() ==
              normalizedEmployeeId &&
          data['date']?.toString() == date;
    }).toList();
    if (matches.length > 1) {
      final canonicalId = _attendanceId(normalizedEmployeeId, date);
      final canonical = matches.where((doc) => doc.id == canonicalId).toList();
      if (canonical.length == 1) return canonical.single.id;
      throw Exception(
        'Multiple Firestore attendance parents exist for employee '
        '$normalizedEmployeeId on $date.',
      );
    }
    return matches.isEmpty
        ? _ownedAttendanceId(normalizedEmployeeId, date, ownerUid)
        : matches.single.id;
  }
}
