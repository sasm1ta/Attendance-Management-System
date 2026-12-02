import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import test, {after, before, beforeEach} from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDocs,
  getDoc,
  setDoc,
} from 'firebase/firestore';

const projectId = 'demo-attendance-admin';
const adminUid = 'omAIPTnUWne0o7sLDVhUnQPMMgp2'; // Real admin UID from Firebase Auth
const employeeUid = '6m7MQwse3sMb3xiCNR0gvrpTFad2';
const employeeId = 'EMP108';

let testEnvLocalRules;
let testEnvProductionRules;

before(async () => {
  const localRules = readFileSync('firestore.rules', 'utf8');
  testEnvLocalRules = await initializeTestEnvironment({
    projectId: 'demo-local-rules',
    firestore: { rules: localRules },
  });

  // Read production rules fetched from live Firebase project
  const productionRules = readFileSync('test/production_rules.rules', 'utf8');
  testEnvProductionRules = await initializeTestEnvironment({
    projectId: 'demo-production-rules',
    firestore: { rules: productionRules },
  });
});

after(async () => {
  await testEnvLocalRules.cleanup();
  await testEnvProductionRules.cleanup();
});

test('PRODUCTION RULES: Rejects admin queries for adminNotifications and attendance sessions subcollection', async () => {
  await testEnvProductionRules.clearFirestore();
  await testEnvProductionRules.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'admins', adminUid), {
      role: 'admin',
      active: true,
    });
    await setDoc(doc(db, 'attendance', 'EMP108_2026-11-27'), {
      employeeId,
      ownerUid: employeeUid,
      date: '2026-11-27',
      active: true,
    });
    await setDoc(doc(db, 'attendance', 'EMP108_2026-11-27', 'sessions', 'session-1'), {
      employeeId,
      ownerUid: employeeUid,
      active: true,
    });
    await setDoc(doc(db, 'adminNotifications', 'notif-1'), {
      title: 'Alert',
      createdAt: new Date(),
    });
  });

  const adminDb = testEnvProductionRules.authenticatedContext(adminUid).firestore();

  // 1. Reading admins doc
  await assertSucceeds(getDoc(doc(adminDb, 'admins', adminUid)));

  // 2. Automated Admin Notifications: MUST FAIL ON PRODUCTION RULES because no match rule exists
  await assertFails(getDocs(collection(adminDb, 'adminNotifications')));

  // 3. Live Admin Monitoring sessions subcollection: MUST FAIL ON PRODUCTION RULES because sessions subcollection is not matched
  await assertFails(getDocs(collection(adminDb, 'attendance', 'EMP108_2026-11-27', 'sessions')));

  // 4. Shifts and Holidays: MUST FAIL ON PRODUCTION RULES because match rules for shifts and holidays do not exist
  await assertFails(getDocs(collection(adminDb, 'shifts')));
  await assertFails(getDocs(collection(adminDb, 'holidays')));
});

test('LOCAL VALIDATED RULES: Succeeds for all admin screens and subcollections', async () => {
  await testEnvLocalRules.clearFirestore();
  await testEnvLocalRules.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'admins', adminUid), {
      role: 'admin',
      active: true,
    });
    await setDoc(doc(db, 'employees', employeeId), {
      employeeId,
      authUid: employeeUid,
      active: true,
    });
    await setDoc(doc(db, 'projectSites', 'site-1'), {
      name: 'Main Office',
      active: true,
    });
    await setDoc(doc(db, 'attendance', 'EMP108_2026-11-27'), {
      recordType: 'attendanceDay',
      employeeId,
      ownerUid: employeeUid,
      date: '2026-11-27',
      active: true,
    });
    await setDoc(doc(db, 'attendance', 'EMP108_2026-11-27', 'sessions', 'session-1'), {
      employeeId,
      ownerUid: employeeUid,
      active: true,
    });
    await setDoc(doc(db, 'adminNotifications', 'notif-1'), {
      title: 'Alert',
      createdAt: new Date(),
    });
    await setDoc(doc(db, 'shifts', 'shift-1'), {
      name: 'General Shift',
    });
    await setDoc(doc(db, 'holidays', 'holiday-1'), {
      name: 'New Year',
    });
  });

  const adminDb = testEnvLocalRules.authenticatedContext(adminUid).firestore();

  // 1. Reading admins doc
  await assertSucceeds(getDoc(doc(adminDb, 'admins', adminUid)));

  // 2. Automated Admin Notifications
  await assertSucceeds(getDocs(collection(adminDb, 'adminNotifications')));

  // 3. Live Admin Monitoring: Attendance parent, sessions subcollection, employees, projectSites
  await assertSucceeds(getDocs(collection(adminDb, 'attendance')));
  await assertSucceeds(getDocs(collection(adminDb, 'attendance', 'EMP108_2026-11-27', 'sessions')));
  await assertSucceeds(getDocs(collection(adminDb, 'employees')));
  await assertSucceeds(getDocs(collection(adminDb, 'projectSites')));

  // 4. Attendance Records: Attendance, sessions, employees, shifts, holidays
  await assertSucceeds(getDocs(collection(adminDb, 'shifts')));
  await assertSucceeds(getDocs(collection(adminDb, 'holidays')));

  // 5. Verify unauthenticated or non-admin cannot access adminNotifications or write shifts
  const empDb = testEnvLocalRules.authenticatedContext(employeeUid).firestore();
  await assertFails(getDocs(collection(empDb, 'adminNotifications')));
  await assertFails(setDoc(doc(empDb, 'shifts', 'shift-2'), { name: 'Unauthorized' }));
});
