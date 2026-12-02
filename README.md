# attendance_management

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
## Implemented attendance capabilities

- Attendance is read and written in Firestore; SharedPreferences is not used as an authorization or checkout fallback.
- Each day can contain multiple nested attendance sessions. Check-in and checkout update the daily parent, session, and UID-scoped active-session lock in Firestore transactions.
- Legacy parent-only records remain readable and are not rewritten as sessions automatically.
- Employee attendance actions verify the signed-in Firebase Auth UID against `employees/{employeeId}.authUid`.
- Lunch start, deadline, return/expiry status, and location details are persisted with the session and mirrored to the daily parent. The client reconciles expiry when it is running or next opened.
- The local Firestore rules require employee `authUid` ownership for attendance writes, limit employee-document reads to the owner or an admin, and validate parent/session/active-lock synchronization for transactional writes. These local rules have not been deployed.
- 15-minute location pings are saved while the Flutter Web page remains active. Browsers may suspend timers when the tab is hidden or closed; tracking is not guaranteed offline or while the browser is suspended.
- Location history is available under each attendance record in the Admin attendance view.
- Lunch-break expiry creates an idempotent admin notification from the Admin Dashboard when it is open and receives the persisted expiry update. No Cloud Function or push notification service is configured, so notification generation is not guaranteed while the admin app is closed.
- The employee attendance calendar reads the signed-in employee's Firestore attendance, assigned/default shift, and holidays to show Present, Absent (including missed scheduled working days and lunch-expiry absences), Holiday, and Week Off statuses along with all sessions.
- Excel reports (`Attendance Report` and `Employee Summary` sheets) show session and aggregated daily durations, missed scheduled working days, holidays, week-offs, and scheduled-day attendance percentages.
- Admin Shift & Holiday Management allows configuring work shifts (start/end times, working days, effective-from date, default shift), assigning shifts to employees, and managing holidays in Firestore (`shifts` and `holidays` collections).
- The local Firestore rules require employee `authUid` ownership for attendance writes, limit employee-document reads to the owner or an admin, validate parent/session/active-lock synchronization for transactional writes, and restrict `shifts`, `holidays`, and `adminNotifications` writes to active admins. These local rules have not been deployed to production.
- Firebase options, Android `INTERNET` permission, and the Google Services Gradle plugin (`com.google.gms.google-services`) are configured for Android and Web in the existing Firebase project (`attendance-management-de-8f1e1`). Android emulator validation uses Firebase Emulators; real-device GPS and background execution still require physical device testing.
- The lunch timer has the same browser suspension limitation: a closed or suspended Web tab cannot guarantee exact one-hour enforcement. Expiry is reconciled on the next active app session.
