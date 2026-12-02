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
  query,
  runTransaction,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';

const projectId = 'demo-attendance';
const uid = 'employee-uid-1';
const adminUid = 'admin-uid-1';
const employeeId = 'EMPTEST1';
const attendanceId = 'EMPTEST1_2026-11-25';
const lockId = `__attendance_lock__${uid}`;
const sessionId = 'session-1';
const ownerContext = () => environment.authenticatedContext(uid);
const ownerDb = () => ownerContext().firestore();
const adminContext = () => environment.authenticatedContext(adminUid);
const adminDb = () => adminContext().firestore();
const lockRef = (db = ownerDb()) => doc(db, 'attendance', lockId);
const parentRef = (db = ownerDb(), id = attendanceId) =>
  doc(db, 'attendance', id);
const sessionRef = (db = ownerDb(), id = attendanceId, sid = sessionId) =>
  doc(db, 'attendance', id, 'sessions', sid);

let environment;

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: {
      rules: readFileSync('firestore.rules', 'utf8'),
    },
  });
});

after(async () => {
  await environment.cleanup();
});

beforeEach(async () => {
  await environment.clearFirestore();
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'admins', adminUid), {
      role: 'admin',
      active: true,
    });
    await setDoc(doc(db, 'employees', employeeId), {
      employeeId,
      authUid: uid,
      active: true,
    });
    await setDoc(doc(db, 'employees', 'EMPTEST2'), {
      employeeId: 'EMPTEST2',
      authUid: 'employee-uid-2',
      active: true,
    });
    await setDoc(doc(db, 'attendance', lockId), {
      recordType: 'attendanceLock',
      employeeId,
      ownerUid: uid,
      active: false,
      activeAttendanceId: null,
      activeSessionId: null,
      activeSessionIsLegacy: false,
    });
    await setDoc(doc(db, 'attendance', attendanceId), {
      recordType: 'attendanceDay',
      employeeId,
      ownerUid: uid,
      date: '2026-11-25',
      active: false,
      activeSessionId: null,
    });
  });
});

test('rejects active parent with no session pointer or lock', async () => {
  await assertFails(
    updateDoc(parentRef(), {
      active: true,
      activeSessionId: null,
    }),
  );
});

test('rejects closing parent while its active session pointer is unchanged', async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'attendance', attendanceId), {
      recordType: 'attendanceDay',
      employeeId,
      ownerUid: uid,
      date: '2026-11-25',
      active: true,
      activeSessionId: sessionId,
    });
    await setDoc(doc(db, 'attendance', lockId), {
      recordType: 'attendanceLock',
      employeeId,
      ownerUid: uid,
      active: true,
      activeAttendanceId: attendanceId,
      activeSessionId: sessionId,
      activeSessionIsLegacy: false,
    });
    await setDoc(doc(db, 'attendance', attendanceId, 'sessions', sessionId), {
      employeeId,
      ownerUid: uid,
      active: true,
      checkInTime: '2026-11-25T08:00:00',
      checkOutTime: null,
    });
  });

  await assertFails(updateDoc(parentRef(), {active: false}));
});

test('allows synchronized check-in, lunch update and expiry with stable pointer, and checkout', async () => {
  const db = ownerDb();
  const parent = parentRef(db);
  const lock = lockRef(db);
  const session = sessionRef(db);

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      await transaction.get(parent);
      await transaction.get(lock);
      await transaction.get(session);
      transaction.set(session, {
        employeeId,
        ownerUid: uid,
        active: true,
        checkInTime: '2026-11-25T08:00:00',
        checkOutTime: null,
        status: 'Present',
      });
      transaction.set(
        parent,
        {active: true, activeSessionId: sessionId, dayStatus: 'Present'},
        {merge: true},
      );
      transaction.set(
        lock,
        {
          active: true,
          activeAttendanceId: attendanceId,
          activeSessionId: sessionId,
          activeSessionIsLegacy: false,
        },
        {merge: true},
      );
    }),
  );

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      const currentSession = await transaction.get(session);
      await transaction.get(parent);
      const lunch = {
        status: 'Lunch Break',
        lunchBreakStatus: 'active',
        lunchBreakStartedAt: '2026-11-25T12:00:00',
        lunchBreakDeadlineAt: '2026-11-25T13:00:00',
      };
      transaction.set(session, {...currentSession.data(), ...lunch});
      transaction.set(parent, lunch, {merge: true});
    }),
  );

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      const currentSession = await transaction.get(session);
      await transaction.get(parent);
      const expiry = {
        status: 'Absent',
        lunchBreakStatus: 'expired',
        lunchBreakExpiredAt: '2026-11-25T13:05:00',
      };
      transaction.set(session, {...currentSession.data(), ...expiry});
      transaction.set(
        parent,
        {...expiry, dayStatus: 'Absent', dayAbsentForLunch: true},
        {merge: true},
      );
    }),
  );

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      const currentSession = await transaction.get(session);
      await transaction.get(parent);
      await transaction.get(lock);
      transaction.set(session, {
        ...currentSession.data(),
        active: false,
        checkOutTime: '2026-11-25T17:00:00',
        status: 'Absent',
      });
      transaction.set(
        parent,
        {
          active: false,
          activeSessionId: null,
          dayStatus: 'Absent',
          dayAbsentForLunch: true,
        },
        {merge: true},
      );
      transaction.set(
        lock,
        {
          active: false,
          activeAttendanceId: null,
          activeSessionId: null,
          activeSessionIsLegacy: false,
        },
        {merge: true},
      );
    }),
  );
});

test('allows legacy parent-only active transition and checkout without a session doc', async () => {
  const db = ownerDb();
  const parent = parentRef(db, 'legacy-day');
  const lock = lockRef(db);
  const legacySessionId = 'legacy_legacy-day';

  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'attendance', 'legacy-day'), {
      recordType: 'attendanceDay',
      employeeId,
      ownerUid: uid,
      date: '2026-11-25',
      checkInTime: '2026-11-25T08:00:00',
      status: 'Present',
    });
  });

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      await transaction.get(parent);
      await transaction.get(lock);
      transaction.set(
        parent,
        {active: true, activeSessionId: legacySessionId},
        {merge: true},
      );
      transaction.set(
        lock,
        {
          active: true,
          activeAttendanceId: 'legacy-day',
          activeSessionId: legacySessionId,
          activeSessionIsLegacy: true,
        },
        {merge: true},
      );
    }),
  );

  await assertSucceeds(
    runTransaction(db, async (transaction) => {
      await transaction.get(parent);
      await transaction.get(lock);
      transaction.set(
        parent,
        {
          active: false,
          activeSessionId: null,
          checkOutTime: '2026-11-25T17:00:00',
          status: 'Completed',
        },
        {merge: true},
      );
      transaction.set(
        lock,
        {
          active: false,
          activeAttendanceId: null,
          activeSessionId: null,
          activeSessionIsLegacy: false,
        },
        {merge: true},
      );
    }),
  );

  assert.equal((await getDoc(sessionRef(db, 'legacy-day', legacySessionId))).exists(), false);
});

test('prevents moving an active lock while leaving its former session open', async () => {
  const db = ownerDb();
  const secondId = 'second-day';
  await environment.withSecurityRulesDisabled(async (context) => {
    const disabledDb = context.firestore();
    await setDoc(doc(disabledDb, 'attendance', secondId), {
      recordType: 'attendanceDay',
      employeeId,
      ownerUid: uid,
      active: true,
      activeSessionId: sessionId,
    });
    await setDoc(doc(disabledDb, 'attendance', secondId, 'sessions', sessionId), {
      employeeId,
      ownerUid: uid,
      active: true,
      checkOutTime: null,
    });
    await setDoc(doc(disabledDb, 'attendance', attendanceId), {
      recordType: 'attendanceDay',
      employeeId,
      ownerUid: uid,
      active: true,
      activeSessionId: sessionId,
    });
    await setDoc(doc(disabledDb, 'attendance', attendanceId, 'sessions', sessionId), {
      employeeId,
      ownerUid: uid,
      active: true,
      checkOutTime: null,
    });
    await setDoc(doc(disabledDb, 'attendance', lockId), {
      recordType: 'attendanceLock',
      employeeId,
      ownerUid: uid,
      active: true,
      activeAttendanceId: attendanceId,
      activeSessionId: sessionId,
      activeSessionIsLegacy: false,
    });
  });

  await assertFails(
    updateDoc(lockRef(db), {activeAttendanceId: secondId}),
  );
});

test('employee can write own locationHistory ping and cannot forge another employee ping', async () => {
  const db = ownerDb();
  await assertSucceeds(
    setDoc(doc(db, 'attendance', attendanceId, 'locationHistory', 'ping-1'), {
      employeeId,
      uid,
      ownerUid: uid,
      latitude: 12.9716,
      longitude: 77.5946,
      accuracy: 15,
      timestamp: '2026-11-25T09:00:00.000',
      insideRegion: true,
    }),
  );

  await assertFails(
    setDoc(doc(db, 'attendance', attendanceId, 'locationHistory', 'ping-forged'), {
      employeeId: 'EMPTEST2',
      uid,
      ownerUid: uid,
      latitude: 12.9716,
      longitude: 77.5946,
    }),
  );
});

test('employee cannot read another employee or create admin notifications', async () => {
  const db = ownerDb();
  await assertFails(getDoc(doc(db, 'employees', 'EMPTEST2')));
  await assertFails(
    setDoc(doc(db, 'adminNotifications', 'employee-attempt'), {
      employeeId,
      ownerUid: uid,
      message: 'not allowed',
    }),
  );
});

test('employee list queries are limited to documents matching authUid', async () => {
  const db = ownerDb();
  const owned = await getDocs(
    query(collection(db, 'employees'), where('authUid', '==', uid)),
  );
  assert.deepEqual(
    owned.docs.map((employee) => employee.id),
    [employeeId],
  );
  await assertFails(getDocs(collection(db, 'employees')));
});

test('shifts and holidays are readable by signed-in employees and writable only by admins', async () => {
  const empDb = ownerDb();
  const admDb = adminDb();

  await assertSucceeds(
    setDoc(doc(admDb, 'shifts', 'general'), {
      id: 'general',
      name: 'General Shift',
      startTime: '09:00',
      endTime: '18:00',
      workingDays: [1, 2, 3, 4, 5],
      isDefault: true,
      active: true,
    }),
  );
  await assertSucceeds(
    setDoc(doc(admDb, 'holidays', '2026-11-26'), {
      id: '2026-11-26',
      date: '2026-11-26',
      name: 'Company Holiday',
      active: true,
    }),
  );

  await assertSucceeds(getDoc(doc(empDb, 'shifts', 'general')));
  await assertSucceeds(getDoc(doc(empDb, 'holidays', '2026-11-26')));

  await assertFails(
    setDoc(doc(empDb, 'shifts', 'emp-shift'), {name: 'Unauthorized'}),
  );
  await assertFails(
    setDoc(doc(empDb, 'holidays', '2026-12-25'), {name: 'Unauthorized'}),
  );
});
