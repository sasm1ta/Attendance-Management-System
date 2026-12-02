import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';

class EmployeeStorage {
  static const String _key = 'employees';
  static const String _adminEmail = 'admin@attendance.local';
  static const String _adminPassword = 'admin123';

  static String employeeEmail(String employeeId) =>
      '${employeeId.trim().toUpperCase()}@attendance.local';

  static Future<bool> signInAdmin() async {
    final auth = FirebaseAuth.instance;

    try {
      await auth.signInWithEmailAndPassword(
        email: _adminEmail,
        password: _adminPassword,
      );

      final uid = auth.currentUser?.uid;
      if (uid == null) return false;

      final adminDoc = await FirebaseFirestore.instance
          .collection('admins')
          .doc(uid)
          .get();

      if (!adminDoc.exists) return false;

      final data = adminDoc.data();
      return data != null && data['role'] == 'admin' && data['active'] == true;
    } catch (_) {
      await auth.signOut();
      return false;
    }
  }

  static Future<void> signOutAdmin() async {
    await FirebaseAuth.instance.signOut();
  }

  static Future<List<Map<String, dynamic>>> _getLocalEmployees() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString(_key);
    if (data == null) return [];

    final decoded = jsonDecode(data);
    if (decoded is! List) return [];

    return decoded
        .map((employee) => Map<String, dynamic>.from(employee as Map))
        .toList();
  }

  static Future<bool> addEmployee({
    required String employeeId,
    required String employeeName,
    required String password,
    String? designation,
    String? shiftId,
    String? shiftName,
  }) async {
    final id = employeeId.trim().toUpperCase();
    final prefs = await SharedPreferences.getInstance();
    final localEmployees = await _getLocalEmployees();

    final localDuplicate = localEmployees.any(
      (employee) => employee['employeeId'].toString().toUpperCase() == id,
    );

    if (localDuplicate) {
      final existingFirebase = await FirebaseFirestore.instance
          .collection('employees')
          .doc(id)
          .get();

      if (!existingFirebase.exists) {
        await _migrateEmployeeToFirebase(
          employeeId: id,
          employeeName: employeeName,
          password: password,
          designation: designation,
          shiftId: shiftId,
          shiftName: shiftName,
        );
      }

      return false;
    }

    final existingFirebase = await FirebaseFirestore.instance
        .collection('employees')
        .doc(id)
        .get();

    if (existingFirebase.exists) {
      return false;
    }

    await _migrateEmployeeToFirebase(
      employeeId: id,
      employeeName: employeeName,
      password: password,
      designation: designation,
      shiftId: shiftId,
      shiftName: shiftName,
    );

    final employee = {
      'employeeId': id,
      'employeeName': employeeName,
      if (designation != null && designation.trim().isNotEmpty)
        'designation': designation.trim(),
      if (shiftId != null && shiftId.trim().isNotEmpty)
        'shiftId': shiftId.trim(),
      if (shiftName != null && shiftName.trim().isNotEmpty)
        'shiftName': shiftName.trim(),
    };

    final saved = await prefs.setString(
      _key,
      jsonEncode([...localEmployees, employee]),
    );

    if (!saved) {
      throw Exception(
        'Unable to save employee locally after Firebase migration',
      );
    }

    return true;
  }

  static Future<void> _migrateEmployeeToFirebase({
    required String employeeId,
    required String employeeName,
    required String password,
    String? designation,
    String? shiftId,
    String? shiftName,
  }) async {
    final firestore = FirebaseFirestore.instance;
    final auth = FirebaseAuth.instance;
    final employeeAuth = await getEmployeeAuth();

    if (!await signInAdmin()) {
      throw Exception('Firebase admin authorization is missing');
    }

    final employeeDoc = await firestore
        .collection('employees')
        .doc(employeeId)
        .get();

    if (employeeDoc.exists) {
      final existing = employeeDoc.data() ?? {};
      if (existing.containsKey('password') ||
          existing.containsKey('passwordHash')) {
        throw Exception(
          'Existing employee document contains credential data. Migration stopped.',
        );
      }
    }

    String? employeeUid;

    try {
      await employeeAuth.createUserWithEmailAndPassword(
        email: employeeEmail(employeeId),
        password: password,
      );

      employeeUid = employeeAuth.currentUser?.uid;
      await employeeAuth.signOut();
    } on FirebaseAuthException catch (error) {
      if (error.code == 'email-already-in-use') {
        try {
          await employeeAuth.signInWithEmailAndPassword(
            email: employeeEmail(employeeId),
            password: password,
          );
          employeeUid = employeeAuth.currentUser?.uid;
        } on FirebaseAuthException {
          throw Exception(
            'Firebase account already exists for $employeeId but the existing password does not match. Migration stopped for safety.',
          );
        }

        await employeeAuth.signOut();
      } else {
        await employeeAuth.signOut();
        rethrow;
      }
    }

    if (!await signInAdmin()) {
      throw Exception('Unable to restore Firebase admin authorization');
    }

    final writeUid = auth.currentUser?.uid;
    if (writeUid == null) {
      throw Exception('No Firebase admin user is authenticated');
    }

    final authorizedAdmin = await firestore
        .collection('admins')
        .doc(writeUid)
        .get();

    final adminData = authorizedAdmin.data();
    if (!authorizedAdmin.exists ||
        adminData?['role'] != 'admin' ||
        adminData?['active'] != true) {
      throw Exception('Authenticated user is not an active Firebase admin');
    }

    final employeeData = <String, dynamic>{
      'employeeId': employeeId,
      'employeeName': employeeName,
      'active': true,
      'authProvider': 'firebase_auth',
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (designation != null && designation.trim().isNotEmpty) {
      employeeData['designation'] = designation.trim();
    }
    if (shiftId != null && shiftId.trim().isNotEmpty) {
      employeeData['shiftId'] = shiftId.trim();
    }
    if (shiftName != null && shiftName.trim().isNotEmpty) {
      employeeData['shiftName'] = shiftName.trim();
    }

    if (employeeUid != null) {
      employeeData['authUid'] = employeeUid;
    }

    await firestore
        .collection('employees')
        .doc(employeeId)
        .set(employeeData, SetOptions(merge: true));
  }

  static Future<void> migrateExistingEmployees() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString(_key);

    if (data == null) return;

    final decoded = jsonDecode(data) as List;

    for (final item in decoded) {
      final employee = Map<String, dynamic>.from(item);
      final employeeId = employee['employeeId'].toString().trim().toUpperCase();
      final employeeName = employee['employeeName']?.toString() ?? employeeId;
      final password = employee['password']?.toString();

      if (employeeId.isEmpty ||
          password == null ||
          password.isEmpty ||
          password.length < 6) {
        continue;
      }

      await _migrateEmployeeToFirebase(
        employeeId: employeeId,
        employeeName: employeeName,
        password: password,
        designation: employee['designation']?.toString(),
      );
    }
  }

  static Future<List<Map<String, dynamic>>> getEmployees() async {
    final prefs = await SharedPreferences.getInstance();
    final localEmployees = <Map<String, dynamic>>[];

    final data = prefs.getString(_key);
    if (data != null) {
      final decoded = jsonDecode(data) as List;
      localEmployees.addAll(
        decoded.map((employee) => Map<String, dynamic>.from(employee)).toList(),
      );
    }

    if (FirebaseAuth.instance.currentUser == null) {
      return localEmployees;
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('employees')
          .get();

      if (snapshot.docs.isNotEmpty) {
        return snapshot.docs.map((doc) {
          final data = Map<String, dynamic>.from(doc.data());
          data.remove('password');
          data.remove('passwordHash');
          return data;
        }).toList();
      }
    } catch (_) {
      // Keep local employees if Firestore is temporarily unavailable.
    }

    return localEmployees;
  }

  static Future<Map<String, dynamic>?> loginEmployee(
    String employeeId,
    String password,
  ) async {
    final id = employeeId.trim().toUpperCase();

    if (id == 'EMP001' && password == '1234') {
      final employeeAuth = await getEmployeeAuth();

      try {
        String? demoUid;

        try {
          await employeeAuth.signInWithEmailAndPassword(
            email: employeeEmail(id),
            password: '123456',
          );
          demoUid = employeeAuth.currentUser?.uid;
        } on FirebaseAuthException catch (error) {
          if (error.code == 'user-not-found' ||
              error.code == 'invalid-credential') {
            await employeeAuth.createUserWithEmailAndPassword(
              email: employeeEmail(id),
              password: '123456',
            );
            demoUid = employeeAuth.currentUser?.uid;
          } else {
            rethrow;
          }
        }

        await employeeAuth.signOut();

        if (demoUid == null) {
          throw Exception('Unable to identify demo employee account');
        }

        if (!await signInAdmin()) {
          throw Exception('Firebase demo admin authorization is unavailable');
        }

        await FirebaseFirestore.instance.collection('employees').doc(id).set({
          'employeeId': id,
          'employeeName': 'Demo Employee',
          'active': true,
          'authProvider': 'firebase_auth',
          'authUid': demoUid,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        await FirebaseAuth.instance.signOut();
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: employeeEmail(id),
          password: '123456',
        );

        return {
          'employeeId': 'EMP001',
          'employeeName': 'Demo Employee',
          'active': true,
          'authUid': demoUid,
        };
      } catch (_) {
        await FirebaseAuth.instance.signOut();
        return null;
      }
    }

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: employeeEmail(id),
        password: password,
      );

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        await FirebaseAuth.instance.signOut();
        return null;
      }

      DocumentSnapshot<Map<String, dynamic>>? employeeDoc;
      final candidateDocIds = <String>{
        id,
        employeeId.trim(),
        employeeId.trim().toLowerCase(),
        uid,
      };
      for (final docId in candidateDocIds) {
        try {
          final directDoc = await FirebaseFirestore.instance
              .collection('employees')
              .doc(docId)
              .get();
          if (directDoc.exists) {
            employeeDoc = directDoc;
            break;
          }
        } catch (_) {
          // Direct doc lookup may fail rules if stored under a different doc ID.
        }
      }

      if (employeeDoc == null) {
        try {
          final query = await FirebaseFirestore.instance
              .collection('employees')
              .where('authUid', isEqualTo: uid)
              .limit(1)
              .get();
          if (query.docs.isNotEmpty) {
            employeeDoc = query.docs.first;
          }
        } catch (_) {}
      }

      if (employeeDoc != null && employeeDoc.exists) {
        final employee = Map<String, dynamic>.from(employeeDoc.data() ?? {});
        employee.remove('password');
        employee.remove('passwordHash');

        final storedId =
            employee['employeeId']?.toString().trim().toUpperCase();
        employee['employeeId'] = (storedId != null && storedId.isNotEmpty)
            ? storedId
            : employeeDoc.id.trim().toUpperCase();

        if (employee['active'] == false) {
          await FirebaseAuth.instance.signOut();
          return null;
        }
        final docAuthUid = employee['authUid']?.toString().trim();
        if (docAuthUid != null && docAuthUid.isNotEmpty && docAuthUid != uid) {
          await FirebaseAuth.instance.signOut();
          return null;
        }

        return employee;
      }

      await FirebaseAuth.instance.signOut();
    } catch (_) {
      await FirebaseAuth.instance.signOut();
    }

    return null;
  }

  static Future<FirebaseAuth> getEmployeeAuth() async {
    FirebaseApp app;

    try {
      app = Firebase.app('employeeCreation');
    } catch (_) {
      app = await Firebase.initializeApp(
        name: 'employeeCreation',
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }

    return FirebaseAuth.instanceFor(app: app);
  }
}
