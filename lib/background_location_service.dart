import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attendance_monitor.dart';
import 'attendance_storage.dart';
import 'firebase_options.dart';
import 'location_service.dart';

const String kBgPrefEmployeeId = 'bg_tracking_employee_id';
const String kBgPrefSessionActive = 'bg_tracking_session_active';
const String kBgPrefSites = 'bg_tracking_project_sites';
const int kForegroundServiceId = 256;
const int kForegroundIntervalMillis = 15 * 60 * 1000; // 15 minutes

/// Top-level callback required by flutter_foreground_task.
/// Runs in a background isolate when the foreground service starts.
@pragma('vm:entry-point')
void backgroundTaskCallback() {
  FlutterForegroundTask.setTaskHandler(BackgroundLocationTaskHandler());
}

/// TaskHandler running in the background isolate.
class BackgroundLocationTaskHandler extends TaskHandler {
  bool _isProcessing = false;
  DateTime? _lastPingTime;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    debugPrint('[BackgroundLocationTask] onStart starter: ${starter.name}');
    await _initFirebaseInIsolate();
    // Execute a location ping on initial start
    await _captureAndSaveLocationPing(timestamp);
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    debugPrint('[BackgroundLocationTask] onRepeatEvent at: $timestamp');
    _captureAndSaveLocationPing(timestamp);
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    debugPrint('[BackgroundLocationTask] onDestroy isTimeout: $isTimeout');
  }

  @override
  void onReceiveData(Object data) {
    debugPrint('[BackgroundLocationTask] onReceiveData: $data');
  }

  @override
  void onNotificationButtonPressed(String id) {}

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp('/');
  }

  @override
  void onNotificationDismissed() {}

  /// Ensures Firebase and Flutter plugins are initialized inside the background isolate.
  Future<void> _initFirebaseInIsolate() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    } catch (e) {
      debugPrint('[BackgroundLocationTask] Firebase init in isolate error: $e');
    }
  }

  /// Captures high-accuracy GPS and records ping through AttendanceStorage.saveLocationPing.
  Future<void> _captureAndSaveLocationPing(DateTime timestamp) async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      await _initFirebaseInIsolate();

      // Read persisted employee ID and active-session flag
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final employeeId = prefs.getString(kBgPrefEmployeeId);
      final isSessionActive = prefs.getBool(kBgPrefSessionActive) ?? false;

      if (employeeId == null || employeeId.trim().isEmpty || !isSessionActive) {
        debugPrint(
          '[BackgroundLocationTask] Skipping ping: no active session or employeeId',
        );
        return;
      }

      if (_lastPingTime != null &&
          timestamp.difference(_lastPingTime!) < const Duration(minutes: 14)) {
        debugPrint(
          '[BackgroundLocationTask] Throttling location ping: '
          '${timestamp.difference(_lastPingTime!).inMinutes}m since last ping (requires 15m pacing).',
        );
        return;
      }

      // Check current Firebase Auth user
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        debugPrint(
          '[BackgroundLocationTask] Skipping ping: Firebase Auth UID is null in isolate',
        );
        return;
      }

      // Check location service & permissions
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('[BackgroundLocationTask] Location service is disabled');
        return;
      }

      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        debugPrint('[BackgroundLocationTask] Location permission not granted');
        return;
      }

      // High-accuracy GPS reading
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 25),
        ),
      );

      // Get readable address
      String address = 'Address unavailable';
      try {
        address = await LocationService.getAddress(
          position.latitude,
          position.longitude,
        );
      } catch (e) {
        debugPrint('[BackgroundLocationTask] Address fetch error: $e');
      }

      // Check site region from persisted sites cache
      bool? insideRegion;
      final rawSites = prefs.getString(kBgPrefSites) ?? prefs.getString('project_sites');
      if (rawSites != null && rawSites.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawSites);
          if (decoded is List) {
            final sites = decoded
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
            if (sites.isNotEmpty) {
              insideRegion = AttendanceMonitor.isPositionInsideAnySite(
                position.latitude,
                position.longitude,
                sites,
              );
            }
          }
        } catch (_) {}
      }

      // Save ping via existing AttendanceStorage.saveLocationPing
      // Preserves Firebase Auth UID, employee ownership, active session, and lock validation
      await AttendanceStorage.saveLocationPing(
        employeeId: employeeId,
        capturedAt: DateTime.now(),
        latitude: position.latitude,
        longitude: position.longitude,
        address: address,
        accuracy: position.accuracy,
        insideRegion: insideRegion,
      );

      _lastPingTime = timestamp;
      debugPrint(
        '[BackgroundLocationTask] Location ping saved successfully for $employeeId',
      );

      // Notify main isolate if active
      FlutterForegroundTask.sendDataToMain({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'address': address,
        'accuracy': position.accuracy,
        'insideRegion': insideRegion,
        'timestamp': DateTime.now().toIso8601String(),
      });

      // Update foreground notification status
      FlutterForegroundTask.updateService(
        notificationTitle: 'Attendance Tracking Active',
        notificationText: 'Last GPS ping recorded at ${_formatTime(DateTime.now())}',
      );
    } catch (e) {
      debugPrint('[BackgroundLocationTask] Error saving location ping: $e');
    } finally {
      _isProcessing = false;
    }
  }

  String _formatTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }
}

/// Helper manager for initializing, requesting permissions, starting and stopping
/// the Android foreground location tracking service.
class BackgroundLocationService {
  static bool _initialized = false;

  /// Initializes the flutter_foreground_task communication port and service options.
  /// Platform-safe: skips gracefully on Web or unsupported platforms.
  static void initializeService() {
    if (kIsWeb || !Platform.isAndroid) return;

    if (_initialized) return;
    _initialized = true;

    // Initialize isolate communication port
    FlutterForegroundTask.initCommunicationPort();

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'attendance_location_service',
        channelName: 'Attendance Location Tracking',
        channelDescription:
            'Periodically records employee location during active work hours for attendance verification.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(kForegroundIntervalMillis),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
  }

  /// Requests notification permission on Android 13+.
  static Future<bool> requestNotificationPermission() async {
    if (kIsWeb || !Platform.isAndroid) return true;

    final permission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (permission != NotificationPermission.granted) {
      final requested =
          await FlutterForegroundTask.requestNotificationPermission();
      return requested == NotificationPermission.granted;
    }
    return true;
  }

  /// Persists tracking state into SharedPreferences for the background isolate.
  static Future<void> persistTrackingState({
    required String employeeId,
    required bool isSessionActive,
    List<Map<String, dynamic>>? projectSites,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kBgPrefEmployeeId, employeeId.trim().toUpperCase());
    await prefs.setBool(kBgPrefSessionActive, isSessionActive);
    if (projectSites != null) {
      await prefs.setString(kBgPrefSites, jsonEncode(projectSites));
    }
  }

  /// Clears persisted tracking state.
  static Future<void> clearTrackingState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kBgPrefEmployeeId);
    await prefs.setBool(kBgPrefSessionActive, false);
    await prefs.remove(kBgPrefSites);
  }

  /// Starts or restarts the Android foreground tracking service.
  /// Does not start if not on Android or already running.
  static Future<void> start({
    required String employeeId,
    List<Map<String, dynamic>>? projectSites,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;

    initializeService();

    await persistTrackingState(
      employeeId: employeeId,
      isSessionActive: true,
      projectSites: projectSites,
    );

    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.restartService();
      return;
    }

    await FlutterForegroundTask.startService(
      serviceId: kForegroundServiceId,
      serviceTypes: [ForegroundServiceTypes.location],
      notificationTitle: 'Attendance Tracking Active',
      notificationText: 'Tracking location for active shift',
      callback: backgroundTaskCallback,
    );
  }

  /// Stops the Android foreground tracking service and cleans persisted session state.
  static Future<void> stop() async {
    if (kIsWeb || !Platform.isAndroid) return;

    await clearTrackingState();

    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
