import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'admin_page.dart';
import 'background_location_service.dart';
import 'employee_storage.dart';
import 'attendance_storage.dart';
import 'location_service.dart';
import 'attendance_monitor.dart';
import 'employee_attendance_calendar.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_options.dart';

const Duration attendanceLocationPingInterval = Duration(minutes: 15);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Android background location tracking communication and service
  BackgroundLocationService.initializeService();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (error) {
    debugPrint('Firebase initialization failed: $error');
  }

  runApp(const AttendanceApp());
}

class AttendanceApp extends StatelessWidget {
  const AttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Attendance Management System',
      theme: ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true),
      home: const LoginPage(),
    );
  }
}

// ================= LOGIN PAGE =================

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final userId = TextEditingController();
  final password = TextEditingController();

  bool isLoggingIn = false;
  bool showPassword = false;

  @override
  void dispose() {
    userId.dispose();
    password.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> login() async {
    if (isLoggingIn) return;

    final id = userId.text.trim().toUpperCase();
    final pass = password.text;

    if (id.isEmpty || pass.isEmpty) {
      showMessage('Enter User ID and Password');
      return;
    }

    setState(() => isLoggingIn = true);

    try {
      if (id == 'ADMIN' && pass == 'admin123') {
        final authorized = await EmployeeStorage.signInAdmin();

        if (!mounted) return;

        if (!authorized) {
          showMessage('Firebase admin authentication failed');
          return;
        }

        await EmployeeStorage.migrateExistingEmployees();

        if (!mounted) return;

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const AdminPage()),
        );
        return;
      }

      final employee = await EmployeeStorage.loginEmployee(id, pass);

      if (!mounted) return;

      if (employee != null) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => AttendancePage(
              employeeId: employee['employeeId'].toString(),
              employeeName: employee['employeeName'].toString(),
              employeeDesignation: employee['designation']?.toString().trim(),
            ),
          ),
        );
        return;
      }

      showMessage('Invalid User ID or Password');
    } catch (e) {
      showMessage('Login error: $e');
    } finally {
      if (mounted) {
        setState(() => isLoggingIn = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF102B5C);
    const blue = Color(0xFF2867D8);

    return Scaffold(
      backgroundColor: const Color(0xFFF3F7FD),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 850;

          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: navy.withOpacity(.10),
                            blurRadius: 35,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Flex(
                        direction: wide ? Axis.horizontal : Axis.vertical,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (wide)
                            Expanded(
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 510,
                                ),
                                padding: const EdgeInsets.all(42),
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [navy, blue],
                                  ),
                                ),
                                child: const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.location_on_rounded,
                                      color: Colors.white,
                                      size: 64,
                                    ),
                                    SizedBox(height: 28),
                                    Text(
                                      'Smart Attendance,\nSimplified.',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 34,
                                        height: 1.18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    SizedBox(height: 20),
                                    Text(
                                      'GPS-based check-in and office region verification in one simple workspace.',
                                      style: TextStyle(
                                        color: Color(0xFFE1ECFF),
                                        fontSize: 16,
                                        height: 1.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (wide)
                            Expanded(child: buildLoginForm(navy, blue, true))
                          else
                            buildLoginForm(navy, blue, false),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget buildLoginForm(Color navy, Color blue, bool wide) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: wide ? 42 : 26,
        vertical: wide ? 52 : 40,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!wide) ...[
            Icon(Icons.location_on_rounded, color: blue, size: 48),
            const SizedBox(height: 14),
          ],
          Text(
            'Welcome back',
            style: TextStyle(
              color: navy,
              fontSize: 29,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Sign in to Attendance Management System',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
          ),
          const SizedBox(height: 32),
          TextField(
            controller: userId,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'User ID',
              hintText: 'Enter your employee or admin ID',
              prefixIcon: const Icon(Icons.badge_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: password,
            obscureText: !showPassword,
            onSubmitted: (_) => login(),
            decoration: InputDecoration(
              labelText: 'Password',
              hintText: 'Enter your password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    showPassword = !showPassword;
                  });
                },
                icon: Icon(
                  showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 26),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: isLoggingIn ? null : login,
              style: ElevatedButton.styleFrom(
                backgroundColor: blue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isLoggingIn
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Sign In',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Location-based attendance portal',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ================= EMPLOYEE DASHBOARD =================

class AttendancePage extends StatefulWidget {
  final String employeeId;
  final String employeeName;
  final String? employeeDesignation;

  const AttendancePage({
    super.key,
    required this.employeeId,
    required this.employeeName,
    this.employeeDesignation,
  });

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage>
    with WidgetsBindingObserver {
  final AttendanceMonitor monitor = AttendanceMonitor();
  Timer? locationPingTimer;
  Timer? lunchTimer;
  bool isCapturingLocationPing = false;
  DateTime? lastLocationPingTime;

  String attendanceStatus = 'Not Checked In';
  String locationStatus = 'Location not detected';
  String regionStatus = 'Not Verified';
  String addressStatus = 'Address not detected';
  String monitoringStatus = 'Monitoring not started';
  String nearestSiteName = 'No project site detected';
  String distanceToSite = '--';
  String workingDuration = '--';

  DateTime? checkInTime;
  DateTime? checkOutTime;
  DateTime? interruptedAt;
  DateTime? lunchStartTime;
  DateTime? lunchDeadline;

  bool isDetecting = false;
  bool isSaving = false;
  bool isInsideRegion = false;

  Position? latestPosition;
  List<Map<String, dynamic>> projectSites = [];
  bool _projectSitesLoaded = false;
  Future<void>? _loadProjectSitesFuture;
  String? selectedProjectSiteId;
  bool _hasManualSiteSelection = false;
  String? activeSessionSiteId;
  String? activeSessionSiteName;
  final Map<String, double> siteDistances = {};

  LatLng? employeeMapLocation;
  List<LatLng> selectedSiteBoundary = [];
  LatLng? selectedSiteCenter;

  bool get canCheckOut =>
      checkInTime != null &&
      checkOutTime == null &&
      (attendanceStatus == 'Present' ||
          attendanceStatus == 'Interrupted' ||
          attendanceStatus == 'Lunch Break' ||
          attendanceStatus == 'Absent');

  bool get activeSiteIsConfigured {
    if (activeSessionSiteId == null && activeSessionSiteName == null) {
      return true;
    }
    return projectSites.any(
      (site) =>
          (activeSessionSiteId != null &&
              (site['id']?.toString() == activeSessionSiteId ||
                  site['name']?.toString() == activeSessionSiteId)) ||
          (activeSessionSiteName != null &&
              site['name']?.toString() == activeSessionSiteName),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      FlutterForegroundTask.addTaskDataCallback(_onReceiveTaskData);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _requestTrackingPermissions();
      });
    }
    loadAttendance();
    loadProjectSites();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!canCheckOut && !_hasManualSiteSelection) {
        detectLocation(fetchAddress: false);
      }
    });
  }

  void _onReceiveTaskData(Object data) {
    if (!mounted) return;
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final lat = map['latitude'] as num?;
      final lng = map['longitude'] as num?;
      final inside = map['insideRegion'] as bool?;
      if (lat != null && lng != null) {
        final latD = lat.toDouble();
        final lngD = lng.toDouble();
        _updateDistancesForLocation(latD, lngD);
        setState(() {
          employeeMapLocation = LatLng(latD, lngD);
          if (inside != null) {
            isInsideRegion = inside;
            regionStatus = inside
                ? 'Inside Permitted Region'
                : 'Outside Permitted Region';
          }
        });
      }
    }
  }

  void _updateDistancesForLocation(double latitude, double longitude) {
    final availableSites = projectSites.isNotEmpty
        ? projectSites
        : <Map<String, dynamic>>[];
    siteDistances.clear();
    for (final site in availableSites) {
      final distance = AttendanceMonitor.distanceToSiteMeters(
        latitude,
        longitude,
        site,
      );
      if (distance == null) continue;
      final rawId = site['id']?.toString() ?? '';
      final trimId = rawId.trim();
      final name = site['name']?.toString().trim() ?? '';
      if (rawId.isNotEmpty) siteDistances[rawId] = distance;
      if (trimId.isNotEmpty) siteDistances[trimId] = distance;
      if (name.isNotEmpty) siteDistances[name] = distance;
    }

    final targetId = selectedProjectSiteId;
    Map<String, dynamic>? targetSite;
    if (targetId != null) {
      final matches = availableSites.where(
        (s) =>
            s['id']?.toString().trim() == targetId.trim() ||
            s['name']?.toString().trim() == targetId.trim(),
      );
      if (matches.isNotEmpty) targetSite = matches.first;
    }
    targetSite ??= AttendanceMonitor.findNearestSite(
      latitude,
      longitude,
      availableSites,
    )?.site;

    if (targetSite != null) {
      final key = targetSite['id']?.toString().trim() ?? '';
      final dist = siteDistances[key] ??
          AttendanceMonitor.distanceToSiteMeters(
            latitude,
            longitude,
            targetSite,
          );
      if (dist != null) {
        distanceToSite = AttendanceMonitor.formatDistance(dist);
      }
    }
  }

  Future<void> _requestTrackingPermissions() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await BackgroundLocationService.requestNotificationPermission();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final deadline = lunchDeadline;
    if (state == AppLifecycleState.resumed &&
        attendanceStatus == 'Lunch Break' &&
        deadline != null &&
        !DateTime.now().isBefore(deadline)) {
      unawaited(expireLunchBreak());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      FlutterForegroundTask.removeTaskDataCallback(_onReceiveTaskData);
    }
    monitor.stopMonitoring();
    locationPingTimer?.cancel();
    lunchTimer?.cancel();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String formatDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  DateTime? _dateTimeFrom(Object? value) {
    if (value is Timestamp) return value.toDate();
    return DateTime.tryParse(value?.toString() ?? '');
  }

  Future<void> loadAttendance() async {
    try {
      final records = await AttendanceStorage.getAttendanceRecords();
      final today = formatDate(DateTime.now());
      final employeeRecords = records
          .where(
            (record) =>
                record['employeeId']?.toString().trim().toUpperCase() ==
                widget.employeeId.trim().toUpperCase(),
          )
          .toList();
      int byCheckIn(Map<String, dynamic> a, Map<String, dynamic> b) {
        final first = _dateTimeFrom(a['checkInTime']);
        final second = _dateTimeFrom(b['checkInTime']);
        if (first == null || second == null) return 0;
        return first.compareTo(second);
      }

      final activeMatches =
          employeeRecords.where(AttendanceStorage.isActiveSession).toList()
            ..sort(byCheckIn);
      final todayMatches =
          employeeRecords.where((record) => record['date'] == today).toList()
            ..sort(byCheckIn);
      final matches = activeMatches.isNotEmpty ? activeMatches : todayMatches;

      if (!mounted || matches.isEmpty) return;

      final record = matches.last;
      final isActiveRecord = activeMatches.isNotEmpty;

      final savedTime = _dateTimeFrom(record['checkInTime']);

      if (savedTime == null) return;

      final savedStatus = record['status']?.toString() ?? 'Present';

      final savedInterruptedAt = record['interruptedAt'];
      final savedCheckOut = record['checkOutTime'];
      final savedDuration = record['workingDuration'];
      final savedLunchStart =
          record['lunchBreakStartedAt'] ?? record['interruptedAt'];
      final savedLunchDeadline = record['lunchBreakDeadlineAt'];
      final savedLunchStatus = record['lunchBreakStatus']?.toString();

      setState(() {
        checkInTime = savedTime;
        attendanceStatus = savedStatus;
        checkOutTime = _dateTimeFrom(savedCheckOut);
        interruptedAt = _dateTimeFrom(savedInterruptedAt);
        lunchStartTime = _dateTimeFrom(savedLunchStart);
        lunchDeadline = _dateTimeFrom(savedLunchDeadline);

        if (savedDuration != null) {
          workingDuration = savedDuration.toString();
        }
        activeSessionSiteId = isActiveRecord
            ? record['projectSiteId']?.toString()
            : null;
        activeSessionSiteName = isActiveRecord
            ? record['projectSiteName']?.toString()
            : null;
        if (isActiveRecord) {
          final activeSite = projectSites.where((site) {
            return (activeSessionSiteId != null &&
                    (site['id']?.toString() == activeSessionSiteId ||
                        site['name']?.toString() == activeSessionSiteId)) ||
                (activeSessionSiteName != null &&
                    site['name']?.toString() == activeSessionSiteName);
          }).toList();
          selectedProjectSiteId = activeSite.isNotEmpty
              ? activeSite.first['id']?.toString() ??
                    activeSite.first['name']?.toString()
              : activeSessionSiteId ?? activeSessionSiteName;
        }
      });

      if (savedLunchStatus == 'active' && lunchDeadline != null) {
        await scheduleLunchExpiry(lunchDeadline!);
        await startLocationTracking();
      } else if (AttendanceStorage.isActiveSession(record)) {
        await startMonitoring();
        await startLocationTracking();
      } else if (savedStatus == 'Completed' || savedCheckOut != null) {
        setState(() {
          monitoringStatus = 'Attendance completed';
        });
      }
    } catch (e) {
      showMessage('Unable to load attendance: $e');
    }
  }

  Future<void> loadProjectSites({bool forceRefresh = false}) {
    if (!forceRefresh && _projectSitesLoaded && projectSites.isNotEmpty) {
      return Future.value();
    }
    if (_loadProjectSitesFuture != null) {
      return _loadProjectSitesFuture!;
    }
    final future = _fetchProjectSites();
    _loadProjectSitesFuture = future;
    return future.whenComplete(() {
      if (identical(_loadProjectSitesFuture, future)) {
        _loadProjectSitesFuture = null;
      }
    });
  }

  Future<void> _fetchProjectSites() async {
    final prefs = await SharedPreferences.getInstance();
    final local = prefs.getString('project_sites');
    final loaded = <Map<String, dynamic>>[];

    if (local != null && local.isNotEmpty) {
      final decoded = jsonDecode(local);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            loaded.add(Map<String, dynamic>.from(item));
          }
        }
      }
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('projectSites')
          .get();
      if (snapshot.docs.isNotEmpty) {
        loaded
          ..clear()
          ..addAll(
            snapshot.docs.map((doc) {
              final data = Map<String, dynamic>.from(doc.data());
              data['id'] ??= doc.id;
              return data;
            }),
          );
      }
    } catch (e) {
      debugPrint('Failed to load projectSites from Firestore: $e');
    }

    // Deduplicate sites by ID/name so duplicate entries never accumulate in list or prefs
    final uniqueLoaded = <Map<String, dynamic>>[];
    final seenKeys = <String>{};
    for (final site in loaded) {
      final key = site['id']?.toString().trim().isNotEmpty == true
          ? site['id']!.toString().trim()
          : (site['name']?.toString().trim() ?? '');
      if (key.isNotEmpty && seenKeys.add(key)) {
        uniqueLoaded.add(site);
      }
    }
    await prefs.setString('project_sites', jsonEncode(uniqueLoaded));

    if (!mounted) return;
    setState(() {
      _projectSitesLoaded = true;
      projectSites = uniqueLoaded;
      if (activeSessionSiteId != null || activeSessionSiteName != null) {
        final activeSite = uniqueLoaded.where((site) {
          return (activeSessionSiteId != null &&
                  (site['id']?.toString() == activeSessionSiteId ||
                      site['name']?.toString() == activeSessionSiteId)) ||
              (activeSessionSiteName != null &&
                  site['name']?.toString() == activeSessionSiteName);
        }).toList();
        selectedProjectSiteId = activeSite.isNotEmpty
            ? activeSite.first['id']?.toString() ??
                  activeSite.first['name']?.toString()
            : (uniqueLoaded.isNotEmpty
                ? (uniqueLoaded.first['id']?.toString() ??
                    uniqueLoaded.first['name']?.toString())
                : null);
      } else if (uniqueLoaded.isNotEmpty &&
          !uniqueLoaded.any(
            (site) =>
                site['id']?.toString() == selectedProjectSiteId ||
                site['name']?.toString() == selectedProjectSiteId,
          )) {
        if (latestPosition != null) {
          final nearestMatch = AttendanceMonitor.findNearestSite(
            latestPosition!.latitude,
            latestPosition!.longitude,
            uniqueLoaded,
          );
          selectedProjectSiteId =
              nearestMatch?.site['id']?.toString() ??
              nearestMatch?.site['name']?.toString() ??
              uniqueLoaded.first['id']?.toString() ??
              uniqueLoaded.first['name']?.toString();
        } else {
          selectedProjectSiteId =
              uniqueLoaded.first['id']?.toString() ??
              uniqueLoaded.first['name']?.toString();
        }
      } else if (uniqueLoaded.isEmpty) {
        selectedProjectSiteId = null;
      }
    });
  }

  List<Map<String, dynamic>> _sitesForActiveSession() {
    if (activeSessionSiteId != null || activeSessionSiteName != null) {
      final matching = projectSites.where((site) {
        return (activeSessionSiteId != null &&
                (site['id']?.toString() == activeSessionSiteId ||
                    site['name']?.toString() == activeSessionSiteId)) ||
            (activeSessionSiteName != null &&
                site['name']?.toString() == activeSessionSiteName);
      }).toList();
      if (matching.isNotEmpty) return matching;
    }
    return projectSites;
  }

  Future<void> startMonitoring() async {
    try {
      if (projectSites.isEmpty) {
        await loadProjectSites();
      }
      if (!mounted) return;

      await monitor.startMonitoring(
        employeeId: widget.employeeId,
        projectSites: _sitesForActiveSession(),
        onInterrupted: handleInterruption,
      );

      if (!mounted) {
        await monitor.stopMonitoring();
        return;
      }

      setState(() {
        monitoringStatus = 'GPS monitoring active';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        monitoringStatus = 'Monitoring unavailable';
      });

      showMessage('GPS monitoring error: $e');
    }
  }

  // START 15-MINUTE LOCATION PING TRACKING
  Future<void> startLocationTracking() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      locationPingTimer?.cancel();
      await BackgroundLocationService.start(
        employeeId: widget.employeeId,
        projectSites: _sitesForActiveSession(),
      );
    } else {
      if (locationPingTimer?.isActive == true) return;
      unawaited(captureLocationPing());
      locationPingTimer = Timer.periodic(attendanceLocationPingInterval, (timer) {
        captureLocationPing();
      });
    }
  }

  // STOP LOCATION PING TRACKING
  Future<void> stopLocationTracking() async {
    locationPingTimer?.cancel();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await BackgroundLocationService.stop();
    }
  }

  // CAPTURE AND SAVE EMPLOYEE LOCATION
  Future<void> captureLocationPing() async {
    if (!mounted ||
        isCapturingLocationPing ||
        (checkOutTime != null || attendanceStatus == 'Completed')) {
      locationPingTimer?.cancel();
      return;
    }

    final now = DateTime.now();
    if (lastLocationPingTime != null &&
        now.difference(lastLocationPingTime!) < const Duration(minutes: 14)) {
      debugPrint(
        'Throttling location ping: last ping was recorded '
        '${now.difference(lastLocationPingTime!).inMinutes} minutes ago (requires 15m pacing).',
      );
      return;
    }

    isCapturingLocationPing = true;

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      String address = 'Address unavailable';

      try {
        address = await LocationService.getAddress(
          position.latitude,
          position.longitude,
        );
      } catch (e) {
        debugPrint('Address error: $e');
      }

      if (projectSites.isEmpty) {
        await loadProjectSites();
      }
      final activeSites = _sitesForActiveSession();
      final pingInsideRegion = activeSites.isNotEmpty
          ? AttendanceMonitor.isPositionInsideAnySite(
              position.latitude,
              position.longitude,
              activeSites,
            )
          : isInsideRegion;

      await AttendanceStorage.saveLocationPing(
        employeeId: widget.employeeId,
        capturedAt: DateTime.now(),
        latitude: position.latitude,
        longitude: position.longitude,
        address: address,
        accuracy: position.accuracy,
        insideRegion: pingInsideRegion,
      );

      if (mounted && activeSites.isNotEmpty) {
        setState(() {
          isInsideRegion = pingInsideRegion;
          employeeMapLocation = LatLng(position.latitude, position.longitude);
        });
      }

      lastLocationPingTime = DateTime.now();
      debugPrint('15-minute location ping saved');
    } catch (e) {
      debugPrint('Location ping error: $e');
    } finally {
      isCapturingLocationPing = false;
    }
  }

  Future<void> handleInterruption() async {
    if (!mounted || attendanceStatus != 'Present') return;

    final position = monitor.lastOutsidePosition;
    if (position == null) {
      showMessage('Unable to capture an accurate lunch-break location.');
      return;
    }

    final now = DateTime.now();

    try {
      await AttendanceStorage.interruptAttendance(
        employeeId: widget.employeeId,
        interruptedAt: now,
        status: 'Lunch Break',
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
      );

      if (!mounted) return;

      setState(() {
        interruptedAt = now;
        attendanceStatus = 'Lunch Break';
        lunchStartTime = now;
        lunchDeadline = now.add(const Duration(hours: 1));
        isInsideRegion = false;
        regionStatus = 'Outside Office Region';
        monitoringStatus = 'Monitoring stopped';
      });

      await scheduleLunchExpiry(lunchDeadline!);

      showMessage('Attendance interrupted: Employee left office region');
    } catch (e) {
      showMessage('Unable to save interruption: $e');
    }
  }

  Future<void> scheduleLunchExpiry(DateTime deadline) async {
    lunchTimer?.cancel();
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      await expireLunchBreak();
      return;
    }
    lunchTimer = Timer(remaining, expireLunchBreak);
  }

  Future<void> expireLunchBreak() async {
    bool expired;
    try {
      expired = await AttendanceStorage.expireLunchBreak(
        employeeId: widget.employeeId,
      );
    } catch (error) {
      debugPrint('Lunch-break expiry could not be persisted: $error');
      if (mounted) {
        showMessage('Unable to update lunch-break status: $error');
      }
      return;
    }

    if (!expired || !mounted) return;
    setState(() {
      attendanceStatus = 'Absent';
      monitoringStatus = 'Lunch break exceeded one hour';
    });
    showMessage('Lunch break exceeded one hour. Attendance marked ABSENT.');
  }
  // ================= GPS LOCATION =================

  Future<bool> detectLocation({
    bool fetchAddress = true,
    bool useFastCheckout = false,
  }) async {
    if (isDetecting) return false;

    setState(() {
      isDetecting = true;
      locationStatus = 'Detecting location...';
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        setState(() {
          locationStatus = 'Please enable GPS';
          isInsideRegion = false;
        });
        showMessage('Please enable your device location');
        return false;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() {
          locationStatus = 'Location permission denied';
          isInsideRegion = false;
        });
        showMessage('Location permission is required');
        return false;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: useFastCheckout
              ? const Duration(seconds: 5)
              : const Duration(seconds: 15),
        ),
      ).catchError((Object error) async {
        if (!useFastCheckout) throw error;
        final last = kIsWeb
            ? null
            : await Geolocator.getLastKnownPosition();
        if (last != null) return last;
        if (latestPosition != null) return latestPosition!;
        throw error;
      });

      if (!AttendanceMonitor.isAccuracyAcceptable(position.accuracy)) {
        if (mounted) {
          setState(() {
            locationStatus =
                'GPS accuracy too low (${position.accuracy.toStringAsFixed(1)} m; max ${AttendanceMonitor.maxGpsAccuracyMeters.toInt()} m)';
            isInsideRegion = false;
            regionStatus = 'Move to an open area and try again';
          });
        }
        return false;
      }

      latestPosition = position;

      final employeeLocation = LatLng(position.latitude, position.longitude);

      employeeMapLocation = employeeLocation;

      if (!_projectSitesLoaded || projectSites.isEmpty) {
        await loadProjectSites();
      }

      final prefs = await SharedPreferences.getInstance();
      final availableSites = List<Map<String, dynamic>>.from(projectSites);
      if (availableSites.isEmpty) {
        final savedSites = prefs.getString('project_sites');
        if (savedSites != null && savedSites.isNotEmpty) {
          final decoded = jsonDecode(savedSites);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map) {
                availableSites.add(Map<String, dynamic>.from(item));
              }
            }
          }
        } else {
          final lat1 = prefs.getDouble('lat1');
          final lng1 = prefs.getDouble('lng1');
          final lat2 = prefs.getDouble('lat2');
          final lng2 = prefs.getDouble('lng2');
          if (lat1 != null && lng1 != null && lat2 != null && lng2 != null) {
            availableSites.add({
              'id': 'legacy_site',
              'name': 'Project Site',
              'lat1': lat1,
              'lng1': lng1,
              'lat2': lat2,
              'lng2': lng2,
            });
          }
        }
      }

      bool foundSite = false;
      bool insideAnySite = false;
      double nearestDistance = double.infinity;
      String nearestName = 'No project site detected';
      String? detectedSiteId;
      List<LatLng> nearestBoundary = [];
      LatLng? nearestCenter;

      siteDistances.clear();
      for (final site in availableSites) {
        final distance = AttendanceMonitor.distanceToSiteMeters(
          position.latitude,
          position.longitude,
          site,
        );
        if (distance == null) continue;
        final rawId = site['id']?.toString() ?? '';
        final trimId = rawId.trim();
        final name = site['name']?.toString().trim() ?? '';
        if (rawId.isNotEmpty) siteDistances[rawId] = distance;
        if (trimId.isNotEmpty) siteDistances[trimId] = distance;
        if (name.isNotEmpty) siteDistances[name] = distance;
      }

      final nearestMatch = AttendanceMonitor.findNearestSite(
        position.latitude,
        position.longitude,
        availableSites,
      );

      Map<String, dynamic>? targetSite = nearestMatch?.site;
      if ((canCheckOut || _hasManualSiteSelection) &&
          selectedProjectSiteId != null) {
        final selected = availableSites
            .where(
              (site) =>
                  site['id']?.toString() == selectedProjectSiteId ||
                  site['name']?.toString() == selectedProjectSiteId,
            )
            .toList();
        if (selected.isNotEmpty) {
          targetSite = selected.first;
        }
      }

      if (targetSite != null) {
        final bounds = AttendanceMonitor.extractBounds(targetSite);
        if (bounds != null) {
          final minLat = bounds['minLat']!;
          final maxLat = bounds['maxLat']!;
          final minLng = bounds['minLng']!;
          final maxLng = bounds['maxLng']!;
          detectedSiteId =
              targetSite['id']?.toString() ?? targetSite['name']?.toString();
          insideAnySite = AttendanceMonitor.isPositionInsideSite(
            position.latitude,
            position.longitude,
            targetSite,
          );
          nearestDistance =
              siteDistances[detectedSiteId] ??
              siteDistances[detectedSiteId?.trim() ?? ''] ??
              AttendanceMonitor.distanceToSiteMeters(
                position.latitude,
                position.longitude,
                targetSite,
              ) ??
              double.infinity;
          nearestName = targetSite['name']?.toString() ?? 'Project Site';
          nearestBoundary = [
            LatLng(minLat, minLng),
            LatLng(minLat, maxLng),
            LatLng(maxLat, maxLng),
            LatLng(maxLat, minLng),
          ];
          final exactCoords =
              AttendanceMonitor.extractExactCoordinates(targetSite);
          nearestCenter = exactCoords != null
              ? LatLng(exactCoords['latitude']!, exactCoords['longitude']!)
              : LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
          foundSite = true;
        }
      }

      if (!mounted) return false;

      setState(() {
        if (!canCheckOut &&
            !_hasManualSiteSelection &&
            detectedSiteId != null &&
            projectSites.isNotEmpty) {
          selectedProjectSiteId = detectedSiteId;
        }
        isInsideRegion = insideAnySite;

        locationStatus = 'Location detected successfully';

        regionStatus = insideAnySite
            ? 'Inside Permitted Region'
            : 'Outside Permitted Region';

        nearestSiteName = foundSite
            ? nearestName
            : 'No project site configured';

        distanceToSite = foundSite && nearestDistance.isFinite
            ? AttendanceMonitor.formatDistance(nearestDistance)
            : '--';

        selectedSiteBoundary = nearestBoundary;
        selectedSiteCenter = nearestCenter;
      });

      if (insideAnySite &&
          (attendanceStatus == 'Lunch Break' ||
              (attendanceStatus == 'Absent' && lunchStartTime != null))) {
        final wasLunchBreak = attendanceStatus == 'Lunch Break';
        final returnedOnTime = await AttendanceStorage.returnFromLunchBreak(
          employeeId: widget.employeeId,
          returnedAt: DateTime.now(),
          latitude: position.latitude,
          longitude: position.longitude,
          accuracy: position.accuracy,
          address: 'Address unavailable',
        );
        if (returnedOnTime != null) {
          lunchTimer?.cancel();
          setState(() {
            attendanceStatus = returnedOnTime ? 'Present' : 'Absent';
            isInsideRegion = true;
            monitoringStatus = returnedOnTime
                ? 'Lunch break completed - Working'
                : 'Attendance marked ABSENT after the lunch limit';
          });
          if (returnedOnTime) {
            await startMonitoring();
            showMessage('Lunch break ended. You are back at work.');
          } else if (wasLunchBreak) {
            showMessage(
              'Lunch break exceeded one hour. Attendance remains ABSENT.',
            );
          }
        }
      }

      return insideAnySite;
    } catch (e) {
      if (mounted) {
        setState(() {
          locationStatus = 'Unable to detect location';
          isInsideRegion = false;
        });
      }

      showMessage('Location error: $e');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          isDetecting = false;
        });
      }
    }
  }

  // ================= ADDRESS =================

  Future<void> updateAddress(Position position) async {
    if (!mounted) return;

    setState(() {
      addressStatus = 'Getting address...';
    });

    try {
      final result = await LocationService.getAddress(
        position.latitude,
        position.longitude,
      );

      if (!mounted) return;

      setState(() {
        addressStatus = result;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        addressStatus = 'Address unavailable';
      });
    }
  }

  // ================= CHECK IN =================

  Future<void> checkIn() async {
    if (isSaving || canCheckOut) return;

    setState(() {
      isSaving = true;
    });

    try {
      if (projectSites.isEmpty) {
        await loadProjectSites();
      }

      if (projectSites.isEmpty) {
        showMessage('No project sites are available for check-in');
        return;
      }

      final targetSiteId = selectedProjectSiteId ??
          (projectSites.isNotEmpty
              ? projectSites.first['id']?.toString() ??
                  projectSites.first['name']?.toString()
              : null);
      final matchingSites = projectSites.where((site) {
        return site['id']?.toString() == targetSiteId ||
            site['name']?.toString() == targetSiteId;
      }).toList();
      final targetSite = matchingSites.isNotEmpty ? matchingSites.first : null;
      final targetSiteName =
          targetSite?['name']?.toString() ?? nearestSiteName;

      final inside = await detectLocation(fetchAddress: false);

      if (!mounted) return;

      if (!inside) {
        final siteLabel = targetSiteName.isNotEmpty &&
                targetSiteName != 'No project site detected' &&
                targetSiteName != 'No project site configured'
            ? 'for "$targetSiteName"'
            : '';
        showMessage(
          'Check-in denied: You are outside the permitted project site region $siteLabel. Distance: $distanceToSite'.trim(),
        );
        return;
      }

      final position = latestPosition;

      if (position == null) {
        showMessage('Unable to get GPS location. Try again.');
        return;
      }

      final now = DateTime.now();
      final coordinates =
          '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';

      await AttendanceStorage.saveAttendance(
        employeeId: widget.employeeId,
        employeeName: widget.employeeName,
        designation: widget.employeeDesignation,
        projectSiteId: selectedProjectSiteId,
        checkInTime: now,
        projectSiteName: nearestSiteName,
        latitude: position.latitude,
        longitude: position.longitude,
        address: coordinates,
        accuracy: position.accuracy,
      );

      if (!mounted) return;

      setState(() {
        checkInTime = now;
        checkOutTime = null;
        attendanceStatus = 'Present';
        activeSessionSiteId = selectedProjectSiteId;
        activeSessionSiteName = nearestSiteName;
        workingDuration = '--';
        monitoringStatus = 'Starting GPS monitoring...';
      });

      await startMonitoring();
      await startLocationTracking();

      showMessage('Check-in successful!');
    } catch (e) {
      showMessage('Check-in failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // ================= CHECK OUT =================

  Future<void> checkOut() async {
    if (!canCheckOut || isSaving || isDetecting) return;
    if (!activeSiteIsConfigured) {
      showMessage(
        'The active project site is not configured. Ask an administrator to restore it before checking out.',
      );
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final inside = await detectLocation(
        fetchAddress: false,
        useFastCheckout: true,
      );

      if (!mounted) return;

      if (!inside) {
        showMessage(
          'Check-out is allowed only inside the permitted project region',
        );
        return;
      }

      final position = latestPosition;

      if (position == null) {
        showMessage('Unable to get current GPS location');
        return;
      }

      final coordinates =
          '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';

      final now = DateTime.now();

      await monitor.stopMonitoring();
      await stopLocationTracking();

      try {
        await AttendanceStorage.checkOutAttendance(
          employeeId: widget.employeeId,
          checkOutTime: now,
          latitude: position.latitude,
          longitude: position.longitude,
          address: coordinates,
          accuracy: position.accuracy,
        );
      } catch (_) {
        if (mounted && canCheckOut) {
          await startMonitoring();
          await startLocationTracking();
        }
        rethrow;
      }

      final startTime = checkInTime;

      String duration = '--';

      if (startTime != null) {
        final difference = now.difference(startTime);

        final hours = difference.inHours;
        final minutes = difference.inMinutes.remainder(60);

        duration = '${hours}h ${minutes}m';
      }

      if (!mounted) return;

      final wasAbsent = attendanceStatus == 'Absent';
      setState(() {
        checkOutTime = now;
        activeSessionSiteId = null;
        activeSessionSiteName = null;
        _hasManualSiteSelection = false;
        workingDuration = duration;
        attendanceStatus = wasAbsent ? 'Absent' : 'Completed';
        monitoringStatus = wasAbsent
            ? 'Attendance completed; day remains ABSENT'
            : 'Attendance completed';
      });

      showMessage('Check-out successful!');
    } catch (e) {
      showMessage('Check-out failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // ================= TIME FORMAT =================

  String formatTime(DateTime? time) {
    if (time == null) return '--';

    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  // ================= INFO CARD =================

  Widget infoCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.04),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 25),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF172554),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ================= MAP =================

  Widget buildLocationMap() {
    final mapCenter =
        employeeMapLocation ??
        selectedSiteCenter ??
        const LatLng(13.0827, 80.2707);

    return Container(
      height: 320,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: FlutterMap(
        options: MapOptions(initialCenter: mapCenter, initialZoom: 16),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.attendance_management',
          ),
          if (selectedSiteBoundary.isNotEmpty)
            PolygonLayer(
              polygons: [
                Polygon<Object>(
                  points: selectedSiteBoundary,
                  color: const Color(0x337C3AED),
                  borderColor: const Color(0xFF7C3AED),
                  borderStrokeWidth: 3,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              if (selectedSiteCenter != null)
                Marker(
                  point: selectedSiteCenter!,
                  width: 45,
                  height: 45,
                  child: const Icon(
                    Icons.location_on,
                    color: Colors.deepPurple,
                    size: 38,
                  ),
                ),
              if (employeeMapLocation != null)
                Marker(
                  point: employeeMapLocation!,
                  width: 45,
                  height: 45,
                  child: const Icon(
                    Icons.person_pin_circle,
                    color: Colors.blue,
                    size: 40,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
  // ================= EMPLOYEE DASHBOARD UI =================

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF102B5C);
    const blue = Color(0xFF2867D8);
    const background = Color(0xFFF3F7FD);

    final statusColor = attendanceStatus == 'Present'
        ? Colors.green
        : attendanceStatus == 'Interrupted'
        ? Colors.orange
        : attendanceStatus == 'Completed'
        ? Colors.blue
        : Colors.grey;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Attendance Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Attendance Calendar',
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (_) =>
                    EmployeeAttendanceCalendar(employeeId: widget.employeeId),
              );
            },
            icon: const Icon(Icons.calendar_month_rounded),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: () async {
              monitor.stopMonitoring();
              await stopLocationTracking();

              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (route) => false,
              );
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // EMPLOYEE WELCOME

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF102B5C),
                        Color(0xFF2867D8),
                        Color(0xFF6546C8),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'WELCOME BACK!',
                        style: TextStyle(
                          color: Color(0xFFDCE8FF),
                          fontSize: 12,
                          letterSpacing: 2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),

                      Builder(
                        builder: (context) {
                          // Deduplicate projectSites by ID so exactly one DropdownMenuItem is built per site ID
                          final uniqueSites = <Map<String, dynamic>>[];
                          final seenItemIds = <String>{};
                          for (final site in projectSites) {
                            final id = site['id']?.toString().trim().isNotEmpty == true
                                ? site['id']!.toString().trim()
                                : (site['name']?.toString().trim() ?? '');
                            if (id.isNotEmpty && seenItemIds.add(id)) {
                              uniqueSites.add(site);
                            }
                          }

                          final sorted = List<Map<String, dynamic>>.from(
                            uniqueSites,
                          );
                          sorted.sort((a, b) {
                            final aId =
                                a['id']?.toString().trim().isNotEmpty == true
                                    ? a['id']!.toString().trim()
                                    : (a['name']?.toString().trim() ?? '');
                            final bId =
                                b['id']?.toString().trim().isNotEmpty == true
                                    ? b['id']!.toString().trim()
                                    : (b['name']?.toString().trim() ?? '');
                            return (siteDistances[aId] ?? double.infinity)
                                .compareTo(
                                  siteDistances[bId] ?? double.infinity,
                                );
                          });

                          final dropdownItems = sorted.map((site) {
                            final id =
                                site['id']?.toString().trim().isNotEmpty == true
                                    ? site['id']!.toString().trim()
                                    : (site['name']?.toString().trim() ?? '');
                            final name =
                                site['name']?.toString() ?? 'Project Site';
                            final rawDist = siteDistances[id] ??
                                siteDistances[
                                    site['name']?.toString().trim() ?? ''];
                            final distanceStr = rawDist != null
                                ? AttendanceMonitor.formatDistance(rawDist)
                                : null;
                            return DropdownMenuItem<String>(
                              value: id,
                              child: Text(
                                '$name${distanceStr == null ? '' : ' — $distanceStr'}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            );
                          }).toList();

                          final effectiveValue = seenItemIds.contains(selectedProjectSiteId)
                              ? selectedProjectSiteId
                              : (dropdownItems.isNotEmpty ? dropdownItems.first.value : null);

                          return DropdownButtonFormField<String>(
                            value: effectiveValue,
                            dropdownColor: navy,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Assigned Project Site / Region',
                              labelStyle: const TextStyle(
                                color: Color(0xFFDCE8FF),
                                fontWeight: FontWeight.w500,
                              ),
                              hintText: projectSites.isEmpty
                                  ? 'Loading project sites...'
                                  : 'Select project site',
                              hintStyle: const TextStyle(color: Colors.white70),
                              prefixIcon: const Icon(
                                Icons.location_city,
                                color: Color(0xFFDCE8FF),
                              ),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.12),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFF93C5FD),
                                  width: 1.2,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Colors.white,
                                  width: 1.8,
                                ),
                              ),
                              disabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                              ),
                            ),
                            items: dropdownItems,
                            onChanged: isSaving || projectSites.isEmpty
                                ? null
                                : (value) {
                                    setState(() {
                                      _hasManualSiteSelection = true;
                                      selectedProjectSiteId = value;
                                      if (value != null) {
                                        final dist = siteDistances[value.trim()] ??
                                            siteDistances[value];
                                        if (dist != null) {
                                          distanceToSite =
                                              AttendanceMonitor.formatDistance(dist);
                                        }
                                      }
                                      if (canCheckOut) {
                                        activeSessionSiteId = value;
                                        final matched = projectSites.where((s) =>
                                            s['id']?.toString() == value ||
                                            s['name']?.toString() == value);
                                        if (matched.isNotEmpty) {
                                          activeSessionSiteName = matched.first['name']?.toString();
                                        }
                                      }
                                    });
                                  },
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Welcome, ${widget.employeeName}'
                        '${(widget.employeeDesignation == null || widget.employeeDesignation!.trim().isEmpty) ? '' : ' — ${widget.employeeDesignation}'}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'Employee ID: ${widget.employeeId}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today,
                            color: Color(0xFFDCE8FF),
                            size: 15,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatDate(DateTime.now()),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (nearestSiteName.isNotEmpty &&
                              nearestSiteName != 'No project site detected' &&
                              nearestSiteName != 'No project site configured') ...[
                            const SizedBox(width: 14),
                            const Text(
                              '•',
                              style: TextStyle(
                                color: Color(0xFFDCE8FF),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.location_on_outlined,
                              color: Color(0xFFDCE8FF),
                              size: 15,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                nearestSiteName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFDCE8FF),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // ATTENDANCE STATUS
                const Text(
                  'Attendance Overview',
                  style: TextStyle(
                    color: navy,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 14),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Current Status',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 14,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(.12),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Text(
                              attendanceStatus,
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      Row(
                        children: [
                          Expanded(
                            child: infoCard(
                              title: 'Check In',
                              value: formatTime(checkInTime),
                              icon: Icons.login_rounded,
                              color: Colors.green,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: infoCard(
                              title: 'Check Out',
                              value: formatTime(checkOutTime),
                              icon: Icons.logout_rounded,
                              color: Colors.blue,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      infoCard(
                        title: 'Working Duration',
                        value: workingDuration,
                        icon: Icons.timer_outlined,
                        color: Colors.deepPurple,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 25),

                // LOCATION SECTION
                const Text(
                  'Location Verification',
                  style: TextStyle(
                    color: navy,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 14),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.my_location, color: blue, size: 25),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'GPS Location',
                              style: TextStyle(
                                color: navy,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Refresh location',
                            onPressed: isDetecting
                                ? null
                                : () => detectLocation(fetchAddress: true),
                            icon: const Icon(Icons.refresh, color: blue),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      Text(
                        locationStatus,
                        style: const TextStyle(color: Color(0xFF475569)),
                      ),

                      const SizedBox(height: 14),

                      infoCard(
                        title: 'Nearest Project Site',
                        value: nearestSiteName,
                        icon: Icons.business,
                        color: Colors.deepPurple,
                      ),

                      const SizedBox(height: 12),

                      infoCard(
                        title: 'Distance to Site',
                        value: distanceToSite,
                        icon: Icons.social_distance,
                        color: Colors.orange,
                      ),

                      const SizedBox(height: 12),

                      infoCard(
                        title: 'Region Verification',
                        value: regionStatus,
                        icon: Icons.verified_user_outlined,
                        color: isInsideRegion ? Colors.green : Colors.red,
                      ),

                      const SizedBox(height: 14),

                      const Text(
                        'Current Address',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      const SizedBox(height: 7),

                      Text(
                        addressStatus,
                        style: const TextStyle(
                          color: navy,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),

                      if (latestPosition != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Latitude: ${latestPosition!.latitude.toStringAsFixed(6)}',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          'Longitude: ${latestPosition!.longitude.toStringAsFixed(6)}',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                          ),
                        ),
                      ],

                      const SizedBox(height: 18),

                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: isDetecting
                              ? null
                              : () => detectLocation(fetchAddress: true),
                          icon: isDetecting
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.gps_fixed),
                          label: Text(
                            isDetecting
                                ? 'Detecting Location...'
                                : 'Detect My Location',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: blue,
                            side: const BorderSide(color: blue),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 25),

                // MAP
                const Text(
                  'Live Location Map',
                  style: TextStyle(
                    color: navy,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 14),

                buildLocationMap(),

                const SizedBox(height: 25),

                // ATTENDANCE ACTIONS
                const Text(
                  'Attendance Actions',
                  style: TextStyle(
                    color: navy,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 14),

                if (!canCheckOut)
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed: isSaving || isDetecting ? null : checkIn,
                      icon: isSaving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.login),
                      label: Text(
                        isSaving ? 'Checking In...' : 'CHECK IN',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  )
                else if (canCheckOut)
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed: isSaving || isDetecting || !isInsideRegion
                          ? null
                          : checkOut,
                      icon: isSaving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.logout),
                      label: Text(
                        isSaving ? 'Checking Out...' : 'CHECK OUT',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  )
                else
                  Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle, color: Colors.blue),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                attendanceStatus == 'Completed'
                                    ? 'Current session completed. You can check in at another permitted project site.'
                                    : 'Attendance status: $attendanceStatus',
                                style: const TextStyle(
                                  color: navy,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton.icon(
                          onPressed: isSaving || isDetecting ? null : checkIn,
                          icon: isSaving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.login),
                          label: Text(
                            isSaving
                                ? 'Checking In...'
                                : 'START NEW SITE SESSION',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: Colors.grey,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                if (checkInTime != null && canCheckOut && !isInsideRegion) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Check-out button will be enabled when you return inside the permitted project region.',
                    style: TextStyle(color: Colors.orange, fontSize: 13),
                  ),
                ],

                const SizedBox(height: 20),

                // MONITORING STATUS
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.monitor_heart_outlined,
                        color: attendanceStatus == 'Present'
                            ? Colors.green
                            : Colors.orange,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Attendance Monitoring',
                              style: TextStyle(
                                color: navy,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              monitoringStatus,
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                const Center(
                  child: Text(
                    'Attendance Management System',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<Position> acquireBestLocation({
    int maximumReadings = 3,
    Duration totalTimeout = const Duration(seconds: 20),
  }) async {
    final stopwatch = Stopwatch()..start();
    Position? bestPosition;

    for (int reading = 0; reading < maximumReadings; reading++) {
      if (stopwatch.elapsed >= totalTimeout) break;

      final remaining = totalTimeout - stopwatch.elapsed;

      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: remaining,
          ),
        );

        if (bestPosition == null || position.accuracy < bestPosition.accuracy) {
          bestPosition = position;
        }

        if (reading < maximumReadings - 1 && stopwatch.elapsed < totalTimeout) {
          await Future<void>.delayed(const Duration(milliseconds: 750));
        }
      } on TimeoutException {
        break;
      } catch (_) {
        if (reading == maximumReadings - 1) rethrow;
      }
    }

    if (bestPosition != null) return bestPosition;

    throw Exception('Unable to obtain a GPS location');
  }
}
