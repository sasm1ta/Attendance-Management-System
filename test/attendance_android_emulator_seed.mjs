import {readFileSync} from 'node:fs';
import {initializeTestEnvironment} from '@firebase/rules-unit-testing';
import {doc, setDoc} from 'firebase/firestore';

const projectId = 'demo-attendance';
const password = 'TestOnly_Attendance_2026!';
const employees = ['ANDROIDTEST', 'OTHERTEST', 'MISMATCHTEST'];
const authEndpoint =
  'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key';

async function createAuthUser(employeeId) {
  const response = await fetch(authEndpoint, {
    method: 'POST',
    headers: {'Content-Type': 'application/json'},
    body: JSON.stringify({
      email: `${employeeId}@attendance.local`,
      password,
      returnSecureToken: true,
    }),
  });
  const result = await response.json();
  if (!response.ok) {
    throw new Error(
      `Could not create emulator user ${employeeId}: ${result.error?.message}`,
    );
  }
  return result.localId;
}

const authUids = Object.fromEntries(
  await Promise.all(employees.map(async (id) => [id, await createAuthUser(id)])),
);

const environment = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules: readFileSync('firestore.rules', 'utf8'),
  },
});

try {
  await environment.clearFirestore();
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'employees', 'ANDROIDTEST'), {
      employeeId: 'ANDROIDTEST',
      employeeName: 'Android Emulator Employee',
      active: true,
      authUid: authUids.ANDROIDTEST,
    });
    await setDoc(doc(db, 'employees', 'OTHERTEST'), {
      employeeId: 'OTHERTEST',
      employeeName: 'Other Test Employee',
      active: true,
      authUid: authUids.OTHERTEST,
    });
    await setDoc(doc(db, 'employees', 'MISMATCHTEST'), {
      employeeId: 'MISMATCHTEST',
      employeeName: 'Mismatched UID Employee',
      active: true,
      authUid: authUids.OTHERTEST,
    });
    await setDoc(doc(db, 'attendance', 'ANDROIDTEST_2026-11-24'), {
      recordType: 'attendanceDay',
      employeeId: 'ANDROIDTEST',
      employeeName: 'Android Emulator Employee',
      ownerUid: authUids.ANDROIDTEST,
      date: '2026-11-24',
      checkInTime: '2026-11-24T08:00:00',
      checkInLatitude: 12.9716,
      checkInLongitude: 77.5946,
      checkInAddress: 'Emulator legacy address',
      checkInAccuracy: 12,
      status: 'Present',
    });
  });
  console.log(JSON.stringify({projectId, accounts: employees.length, seeded: true}));
} finally {
  await environment.cleanup();
}
