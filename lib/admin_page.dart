import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'region_page.dart';
import 'add_employee_page.dart';
import 'attendance_records_page.dart';
import 'attendance_report_calculator.dart';
import 'attendance_storage.dart';
import 'shift_holiday_page.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  static const Color navy = Color(0xFF102B5C);
  static const Color blue = Color(0xFF2867D8);
  static const Color background = Color(0xFFF3F7FD);

  void openRegion(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const RegionPage()),
    );
  }

  void openAddEmployee(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddEmployeePage()),
    );
  }

  void openAttendance(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AttendanceRecordsPage()),
    );
  }

  void openShiftHoliday(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ShiftHolidayPage()),
    );
  }

  Widget menuItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: Material(
        color: selected ? blue : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              children: [
                Icon(icon, color: Colors.white, size: 21),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget sidebar(BuildContext context) {
    return Container(
      width: 245,
      color: navy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 34, 20, 30),
            child: Row(
              children: [
                Icon(Icons.location_on_rounded, color: Colors.white, size: 34),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Attendance\nManagement',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),

          menuItem(
            context,
            icon: Icons.dashboard_rounded,
            title: 'Dashboard',
            selected: true,
            onTap: () {},
          ),

          menuItem(
            context,
            icon: Icons.person_add_alt_1_rounded,
            title: 'Add Employee',
            onTap: () => openAddEmployee(context),
          ),

          menuItem(
            context,
            icon: Icons.map_rounded,
            title: 'Define Office Region',
            onTap: () => openRegion(context),
          ),

          menuItem(
            context,
            icon: Icons.assignment_rounded,
            title: 'Attendance Records',
            onTap: () => openAttendance(context),
          ),

          menuItem(
            context,
            icon: Icons.event_available_rounded,
            title: 'Shift & Holiday',
            onTap: () => openShiftHoliday(context),
          ),

          const Spacer(),

          const Padding(
            padding: EdgeInsets.all(22),
            child: Text(
              'Admin Workspace',
              style: TextStyle(color: Color(0xFFB8C9E8), fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget featureCard({
    required IconData icon,
    required String title,
    required String description,
    required VoidCallback onTap,
    required Color color,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE3EAF4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 55,
                height: 55,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 28),
              ),

              const SizedBox(height: 20),

              Text(
                title,
                style: const TextStyle(
                  color: navy,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 10),

              Text(
                description,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 20),

              Row(
                children: [
                  Text(
                    'Open',
                    style: TextStyle(color: color, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded, color: color, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget dashboardContent(BuildContext context) {
    final date = DateTime.now();

    final today =
        '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFE2EDFF),
                    radius: 23,
                    child: Icon(
                      Icons.admin_panel_settings_rounded,
                      color: blue,
                      size: 27,
                    ),
                  ),

                  const SizedBox(width: 14),

                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome, Admin!',
                          style: TextStyle(
                            color: navy,
                            fontSize: 27,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Manage your attendance system',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Text(
                    today,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 34),

              const _LiveDashboardSection(),

              const SizedBox(height: 30),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [navy, blue]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.waving_hand_rounded,
                      color: Colors.amberAccent,
                      size: 30,
                    ),

                    SizedBox(height: 14),

                    Text(
                      'Attendance Management Dashboard',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    SizedBox(height: 10),

                    Text(
                      'Manage employees, define office boundaries, '
                      'and track attendance from one place.',
                      style: TextStyle(
                        color: Color(0xFFE1ECFF),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 34),

              const Text(
                'Quick Actions',
                style: TextStyle(
                  color: navy,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                'Choose an option to get started.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),

              const SizedBox(height: 24),

              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;

                  final cards = [
                    featureCard(
                      icon: Icons.person_add_alt_1_rounded,
                      title: 'Add Employee',
                      description:
                          'Register new employees with their '
                          'name, employee ID and password.',
                      color: blue,
                      onTap: () => openAddEmployee(context),
                    ),

                    featureCard(
                      icon: Icons.map_rounded,
                      title: 'Define Office Region',
                      description:
                          'Select two points on the map to '
                          'define the office or site boundary.',
                      color: const Color(0xFF0F9D82),
                      onTap: () => openRegion(context),
                    ),

                    featureCard(
                      icon: Icons.assignment_rounded,
                      title: 'Attendance Records',
                      description:
                          'View employee check-in details '
                          'and attendance status.',
                      color: const Color(0xFFF59E0B),
                      onTap: () => openAttendance(context),
                    ),

                    featureCard(
                      icon: Icons.event_available_rounded,
                      title: 'Shift & Holiday',
                      description:
                          'Manage employee work shifts, working days '
                          'and holidays.',
                      color: const Color(0xFF7C3AED),
                      onTap: () => openShiftHoliday(context),
                    ),
                  ];

                  if (!wide) {
                    return Column(
                      children: [
                        for (final card in cards) ...[
                          SizedBox(width: double.infinity, child: card),
                          const SizedBox(height: 16),
                        ],
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (int i = 0; i < cards.length; i++) ...[
                        Expanded(child: cards[i]),
                        if (i < cards.length - 1) const SizedBox(width: 16),
                      ],
                    ],
                  );
                },
              ),

              const SizedBox(height: 30),

              const Center(
                child: Text(
                  'GPS-Based Attendance Management System',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Admin Dashboard',
          style: TextStyle(color: navy, fontWeight: FontWeight.bold),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final showSidebar = constraints.maxWidth >= 900;

          return Row(
            children: [
              if (showSidebar) sidebar(context),

              Expanded(child: dashboardContent(context)),
            ],
          );
        },
      ),
    );
  }
}

class _LiveDashboardSection extends StatefulWidget {
  const _LiveDashboardSection();

  @override
  State<_LiveDashboardSection> createState() => _LiveDashboardSectionState();
}

class _LiveDashboardSectionState extends State<_LiveDashboardSection> {
  static const Color navy = AdminPage.navy;
  static const Color blue = AdminPage.blue;

  late final _AdminDashboardFeed feed;

  @override
  void initState() {
    super.initState();
    feed = _AdminDashboardFeed()..start();
  }

  @override
  void dispose() {
    feed.dispose();
    super.dispose();
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  String _formatPingDateTime(Object? value) {
    if (value == null) return '--';
    final dt = AttendanceReportCalculator.dateTimeFrom(value);
    if (dt == null) return value.toString();

    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final dateStr = '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$dateStr, $hour:$minute $period';
  }

  String _formatTime(Object? value) {
    final time = AttendanceReportCalculator.dateTimeFrom(value);
    if (time == null) return '--';
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${time.hour >= 12 ? 'PM' : 'AM'}';
  }

  List<_SiteMetric> _siteMetrics() {
    final metrics = <String, _SiteMetric>{};

    for (final site in feed.sites) {
      final id = site['id']?.toString() ?? '';
      final name = site['name']?.toString().trim() ?? '';
      final key = id.isEmpty ? name : id;
      if (key.isEmpty) continue;
      metrics.putIfAbsent(
        key,
        () => _SiteMetric(name: name.isEmpty ? 'Project Site' : name),
      );
    }

    for (final record in feed.records) {
      if (AttendanceReportCalculator.dateKey(record['date']) != _todayKey()) {
        continue;
      }

      final recordSiteId = record['projectSiteId']?.toString() ?? '';
      final recordSiteName = record['projectSiteName']?.toString().trim() ?? '';
      Map<String, dynamic>? matchingSite;
      for (final site in feed.sites) {
        if ((recordSiteId.isNotEmpty &&
                site['id']?.toString() == recordSiteId) ||
            (recordSiteName.isNotEmpty &&
                site['name']?.toString().trim() == recordSiteName)) {
          matchingSite = site;
          break;
        }
      }

      final siteId = recordSiteId.isNotEmpty
          ? recordSiteId
          : matchingSite?['id']?.toString();
      final name = recordSiteName.isNotEmpty
          ? recordSiteName
          : matchingSite?['name']?.toString() ?? 'Unassigned';
      final key = siteId == null || siteId.isEmpty ? name : siteId;
      final metric = metrics.putIfAbsent(key, () => _SiteMetric(name: name));
      metric.sessions++;
      if (feed.isActive(record)) metric.activeSessions++;
      final employeeId = record['employeeId']?.toString();
      if (employeeId != null && employeeId.isNotEmpty) {
        metric.employeeIds.add(employeeId);
      }
    }

    final result = metrics.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Icon(icon, color: blue, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: navy,
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageCard(String message, {bool error = false}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EAF4)),
      ),
      child: Row(
        children: [
          Icon(
            error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            color: error ? Colors.red : const Color(0xFF64748B),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: error ? Colors.red.shade700 : const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _notificationsSection() {
    final error = feed.notificationsError;
    if (error != null) {
      return _messageCard(
        'Admin notifications could not be loaded: $error',
        error: true,
      );
    }
    if (!feed.hasNotificationsSnapshot) {
      return const Center(child: CircularProgressIndicator());
    }
    if (feed.notifications.isEmpty) {
      return _messageCard('No automated admin notifications.');
    }

    return Column(
      children: [
        for (final notification in feed.notifications.take(8))
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E8),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF5D78F)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  color: Color(0xFFB7791F),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${notification['employeeName'] ?? notification['employeeId'] ?? 'Employee'} '
                        'exceeded the one-hour lunch limit.',
                        style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${notification['employeeId'] ?? '--'} · '
                        '${notification['projectSiteName'] ?? 'Site unavailable'}'
                        '${notification['createdAtText'] == null ? '' : ' · ${_formatTime(notification['createdAtText'])}'}',
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _monitoringSection() {
    final error = feed.attendanceError;
    if (error != null) {
      return _messageCard(
        'Live attendance could not be loaded: $error',
        error: true,
      );
    }
    if (!feed.hasAttendanceSnapshot) {
      return const Center(child: CircularProgressIndicator());
    }

    final activeRecords = feed.records.where(feed.isActive).toList()
      ..sort((a, b) {
        final first = AttendanceReportCalculator.dateTimeFrom(a['checkInTime']);
        final second = AttendanceReportCalculator.dateTimeFrom(
          b['checkInTime'],
        );
        if (first == null || second == null) return 0;
        return second.compareTo(first);
      });

    if (activeRecords.isEmpty) {
      return _messageCard('No active attendance sessions right now.');
    }

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE3EAF4)),
          ),
          child: Row(
            children: [
              const Icon(Icons.circle, size: 10, color: Color(0xFF138A63)),
              const SizedBox(width: 9),
              Text(
                '${activeRecords.length} active session'
                '${activeRecords.length == 1 ? '' : 's'} · Live from Firestore',
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final record in activeRecords.take(8))
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE3EAF4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Color(0xFFE9F1FF),
                      child: Icon(Icons.badge_outlined, color: blue),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record['employeeName']?.toString() ??
                                record['employeeId']?.toString() ??
                                'Unknown employee',
                            style: const TextStyle(
                              color: navy,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${record['employeeId'] ?? '--'} · '
                            '${record['projectSiteName'] ?? 'Site unavailable'}',
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          record['status']?.toString() ?? 'Present',
                          style: const TextStyle(
                            color: blue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatTime(record['checkInTime']),
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () async {
                        final empId = record['employeeId']?.toString() ?? '';
                        final dateStr = AttendanceReportCalculator.dateKey(record['date']);
                        if (empId.isEmpty) return;
                        final history = await AttendanceStorage.getLocationHistory(
                          employeeId: empId,
                          date: dateStr,
                          attendanceParentId:
                              record['attendanceParentId']?.toString() ??
                                  record['parentDocId']?.toString(),
                        );
                        if (!mounted) return;
                        showDialog<void>(
                          context: context,
                          builder: (dialogCtx) => AlertDialog(
                            title: Text('15-Minute Location Pings (${record['employeeName'] ?? empId})'),
                            content: SizedBox(
                              width: 600,
                              height: 380,
                              child: history.isEmpty
                                  ? const Center(child: Text('No location pings recorded for this active session yet.'))
                                  : ListView.builder(
                                      itemCount: history.length,
                                      itemBuilder: (_, idx) {
                                        final ping = history[idx];
                                        final outside = ping['insideRegion'] == false;
                                        return ListTile(
                                          dense: true,
                                          leading: Icon(
                                            outside ? Icons.warning_amber_rounded : Icons.location_on_rounded,
                                            color: outside ? Colors.red : const Color(0xFF138A63),
                                          ),
                                          title: Text(ping['address']?.toString() ?? 'Address unavailable'),
                                          subtitle: Text(
                                            'Time: ${_formatPingDateTime(ping['timestamp'])}\nCoordinates: ${ping['latitude']}, ${ping['longitude']} (Accuracy: ${ping['accuracy'] ?? '--'} m)${outside ? '\nOutside permitted region' : ''}',
                                          ),
                                        );
                                      },
                                    ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialogCtx),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.timeline_rounded, size: 16),
                      label: const Text('View 15-Min Pings', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (activeRecords.length > 8)
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${activeRecords.length - 8} more active sessions',
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _siteAnalyticsSection() {
    final error = feed.sitesError;
    if (error != null) {
      return _messageCard(
        'Project sites could not be loaded: $error',
        error: true,
      );
    }
    if (!feed.hasSitesSnapshot) {
      return const Center(child: CircularProgressIndicator());
    }

    final metrics = _siteMetrics();
    if (metrics.isEmpty) {
      return _messageCard('No project sites or attendance sessions found.');
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth >= 760
            ? (constraints.maxWidth - 24) / 3
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: const Color(0xFFE3EAF4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        metric.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 13),
                      Text(
                        '${metric.employeeIds.length} employees · '
                        '${metric.sessions} sessions today',
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${metric.activeSessions} active now',
                        style: const TextStyle(
                          color: Color(0xFF138A63),
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _employeeDirectorySection() {
    final error = feed.employeesError;
    if (error != null) {
      return _messageCard(
        'Employee details could not be loaded: $error',
        error: true,
      );
    }
    if (!feed.hasEmployeesSnapshot) {
      return const Center(child: CircularProgressIndicator());
    }
    if (feed.employees.isEmpty) {
      return _messageCard('No employee records found.');
    }

    final employees = List<Map<String, dynamic>>.from(feed.employees)
      ..sort(
        (a, b) => (a['employeeName']?.toString() ?? '').toLowerCase().compareTo(
          (b['employeeName']?.toString() ?? '').toLowerCase(),
        ),
      );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE3EAF4)),
      ),
      child: Column(
        children: [
          for (var index = 0; index < employees.length; index++) ...[
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE9F1FF),
                child: Icon(Icons.person_outline_rounded, color: blue),
              ),
              title: Text(
                employees[index]['employeeName']?.toString() ??
                    'Unknown employee',
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${employees[index]['employeeId'] ?? '--'}'
                '${(employees[index]['designation']?.toString().trim().isNotEmpty ?? false) ? ' — ${employees[index]['designation']}' : ''}',
              ),
              trailing: employees[index]['active'] == false
                  ? const Text(
                      'Inactive',
                      style: TextStyle(color: Color(0xFF64748B)),
                    )
                  : const Text(
                      'Active',
                      style: TextStyle(
                        color: Color(0xFF138A63),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
            if (index < employees.length - 1)
              const Divider(height: 1, indent: 64),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: feed,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Automated Admin Notifications',
            Icons.notifications_active_rounded,
          ),
          _notificationsSection(),
          const SizedBox(height: 28),
          _sectionTitle('Live Admin Monitoring', Icons.sensors_rounded),
          _monitoringSection(),
          const SizedBox(height: 28),
          _sectionTitle(
            'Site-wise Attendance Analytics',
            Icons.analytics_rounded,
          ),
          _siteAnalyticsSection(),
          const SizedBox(height: 28),
          _sectionTitle('Employees and Designations', Icons.groups_rounded),
          _employeeDirectorySection(),
        ],
      ),
    );
  }
}

class _SiteMetric {
  _SiteMetric({required this.name});

  final String name;
  final Set<String> employeeIds = {};
  int sessions = 0;
  int activeSessions = 0;
}

class _AdminDashboardFeed extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Map<String, Map<String, dynamic>> _parents = {};
  final Map<String, DocumentReference<Map<String, dynamic>>> _parentRefs = {};
  final Map<String, List<Map<String, dynamic>>> _sessions = {};
  final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
  _sessionSubscriptions = {};

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _attendanceSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sitesSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _employeesSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _notificationsSubscription;

  List<Map<String, dynamic>> sites = [];
  List<Map<String, dynamic>> employees = [];
  List<Map<String, dynamic>> notifications = [];
  bool hasAttendanceSnapshot = false;
  bool hasSitesSnapshot = false;
  bool hasEmployeesSnapshot = false;
  bool hasNotificationsSnapshot = false;
  bool _isVerifiedAdmin = false;
  bool _disposed = false;
  String? attendanceError;
  String? sitesError;
  String? employeesError;
  String? notificationsError;

  void start() {
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        throw StateError('Sign in as an administrator to view this dashboard.');
      }
      final admin = await _firestore.collection('admins').doc(uid).get();
      final data = admin.data();
      if (!admin.exists ||
          data?['role'] != 'admin' ||
          data?['active'] != true) {
        throw StateError('An active administrator account is required.');
      }
      if (_disposed) return;
      _isVerifiedAdmin = true;
    } catch (error) {
      if (_disposed) return;
      final message = 'Admin authorization failed: $error';
      attendanceError = message;
      sitesError = message;
      employeesError = message;
      notificationsError = message;
      hasAttendanceSnapshot = true;
      hasSitesSnapshot = true;
      hasEmployeesSnapshot = true;
      hasNotificationsSnapshot = true;
      notifyListeners();
      return;
    }

    _attendanceSubscription = _firestore
        .collection('attendance')
        .snapshots()
        .listen(
          _receiveAttendance,
          onError: (Object error) {
            attendanceError = error.toString();
            hasAttendanceSnapshot = true;
            notifyListeners();
          },
        );
    _notificationsSubscription = _firestore
        .collection('adminNotifications')
        .snapshots()
        .listen(
          (snapshot) {
            notifications =
                snapshot.docs.map((doc) {
                  final data = Map<String, dynamic>.from(doc.data());
                  data['notificationId'] = doc.id;
                  final createdAt = data['createdAt'];
                  if (createdAt is Timestamp) {
                    data['createdAtText'] = createdAt
                        .toDate()
                        .toIso8601String();
                  }
                  return data;
                }).toList()..sort(
                  (a, b) => (b['createdAtText']?.toString() ?? '').compareTo(
                    a['createdAtText']?.toString() ?? '',
                  ),
                );
            notificationsError = null;
            hasNotificationsSnapshot = true;
            notifyListeners();
          },
          onError: (Object error) {
            notificationsError = error.toString();
            hasNotificationsSnapshot = true;
            notifyListeners();
          },
        );
    _sitesSubscription = _firestore
        .collection('projectSites')
        .snapshots()
        .listen(
          (snapshot) {
            sites = snapshot.docs.map((doc) {
              final data = Map<String, dynamic>.from(doc.data());
              data['id'] ??= doc.id;
              return data;
            }).toList();
            sitesError = null;
            hasSitesSnapshot = true;
            notifyListeners();
          },
          onError: (Object error) {
            sitesError = error.toString();
            hasSitesSnapshot = true;
            notifyListeners();
          },
        );
    _employeesSubscription = _firestore
        .collection('employees')
        .snapshots()
        .listen(
          (snapshot) {
            employees = snapshot.docs.map((doc) {
              final data = Map<String, dynamic>.from(doc.data());
              data['employeeId'] ??= doc.id;
              data.remove('password');
              data.remove('passwordHash');
              return data;
            }).toList();
            employeesError = null;
            hasEmployeesSnapshot = true;
            notifyListeners();
          },
          onError: (Object error) {
            employeesError = error.toString();
            hasEmployeesSnapshot = true;
            notifyListeners();
          },
        );
  }

  void _receiveAttendance(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final nextParents = <String, Map<String, dynamic>>{};
    final nextRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    for (final doc in snapshot.docs) {
      final data = doc.data();
      if (data['recordType'] == 'attendanceLock') continue;
      nextParents[doc.id] = Map<String, dynamic>.from(data);
      nextRefs[doc.id] = doc.reference;
    }

    for (final id in _sessionSubscriptions.keys.toList()) {
      if (!nextRefs.containsKey(id)) {
        unawaited(_sessionSubscriptions.remove(id)!.cancel());
        _sessions.remove(id);
      }
    }
    _parents
      ..clear()
      ..addAll(nextParents);
    _parentRefs
      ..clear()
      ..addAll(nextRefs);

    for (final entry in nextParents.entries) {
      _maybeCreateLunchNotification(entry.key, entry.value);
    }

    for (final entry in nextRefs.entries) {
      if (_sessionSubscriptions.containsKey(entry.key)) continue;
      _sessionSubscriptions[entry.key] = entry.value
          .collection('sessions')
          .snapshots()
          .listen(
            (sessionSnapshot) {
              _sessions[entry.key] = sessionSnapshot.docs.map((doc) {
                final data = Map<String, dynamic>.from(doc.data());
                data['sessionId'] = doc.id;
                _maybeCreateLunchNotification(entry.key, {
                  ...(_parents[entry.key] ?? {}),
                  ...data,
                });
                return data;
              }).toList();
              attendanceError = null;
              hasAttendanceSnapshot = true;
              notifyListeners();
            },
            onError: (Object error) {
              attendanceError = error.toString();
              hasAttendanceSnapshot = true;
              notifyListeners();
            },
          );
    }

    attendanceError = null;
    hasAttendanceSnapshot = true;
    notifyListeners();
  }

  void _maybeCreateLunchNotification(
    String attendanceId,
    Map<String, dynamic> record,
  ) {
    if (!_isVerifiedAdmin || record['lunchBreakExpiredAt'] == null) return;

    final employeeId = record['employeeId']?.toString();
    if (employeeId == null || employeeId.isEmpty) return;
    final sessionId =
        record['sessionId']?.toString() ??
        record['activeSessionId']?.toString() ??
        record['lastSessionId']?.toString() ??
        'legacy_$attendanceId';
    final notificationId =
        'lunch_expired_${Uri.encodeComponent(attendanceId)}_'
        '${Uri.encodeComponent(sessionId)}';
    final reference = _firestore
        .collection('adminNotifications')
        .doc(notificationId);

    unawaited(
      _firestore
          .runTransaction((transaction) async {
            final existing = await transaction.get(reference);
            if (existing.exists) return;
            transaction.set(reference, {
              'type': 'lunch_break_expired',
              'employeeId': employeeId,
              'employeeName': record['employeeName'],
              'attendanceId': attendanceId,
              'sessionId': sessionId,
              'projectSiteName': record['projectSiteName'],
              'lunchStartTime': record['lunchBreakStartedAt'],
              'lunchBreakExpiredAt': record['lunchBreakExpiredAt'],
              'createdAt': FieldValue.serverTimestamp(),
            });
          })
          .catchError((Object error) {
            notificationsError = 'Unable to save lunch-break alert: $error';
            hasNotificationsSnapshot = true;
            notifyListeners();
          }),
    );
  }

  List<Map<String, dynamic>> get records {
    final result = <Map<String, dynamic>>[];
    for (final entry in _parents.entries) {
      final parent = entry.value;
      final sessions = _sessions[entry.key] ?? const [];
      final sessionIds = <String>{};

      for (final storedSession in sessions) {
        final session = Map<String, dynamic>.from(storedSession);
        final sessionId = session['sessionId']?.toString();
        if (sessionId != null) sessionIds.add(sessionId);
        session['dayStatus'] ??= parent['dayStatus'];
        session['dayAbsentForLunch'] ??= parent['dayAbsentForLunch'];
        session['_parentActive'] = parent['active'];
        session['_parentActiveSessionId'] = parent['activeSessionId'];
        session['_parentActiveSessionIsLegacy'] =
            parent['activeSessionIsLegacy'];

        if (parent['sessionId']?.toString() == sessionId &&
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
        result.add(session);
      }

      final embeddedSessionId = parent['sessionId']?.toString();
      if (parent['checkInTime'] != null &&
          (embeddedSessionId == null ||
              !sessionIds.contains(embeddedSessionId))) {
        final legacy = Map<String, dynamic>.from(parent);
        if (parent['activeSessionIsLegacy'] == true &&
            parent['activeSessionId'] != null) {
          legacy['sessionId'] = parent['activeSessionId'];
        }
        legacy['_parentActive'] = parent['active'];
        legacy['_parentActiveSessionId'] = parent['activeSessionId'];
        legacy['_parentActiveSessionIsLegacy'] =
            parent['activeSessionIsLegacy'];
        result.add(legacy);
      }
    }

    result.sort((a, b) {
      final first = AttendanceReportCalculator.dateTimeFrom(a['checkInTime']);
      final second = AttendanceReportCalculator.dateTimeFrom(
        b['checkInTime'],
      );
      if (first == null || second == null) return 0;
      return second.compareTo(first);
    });
    return result;
  }

  bool isActive(Map<String, dynamic> record) {
    if (record['checkOutTime'] != null) return false;
    if (record['_parentActive'] == false &&
        record['_parentActiveSessionId'] == null) {
      return false;
    }

    final parentSessionId = record['_parentActiveSessionId']?.toString();
    if (parentSessionId != null && parentSessionId.isNotEmpty) {
      return record['sessionId']?.toString() == parentSessionId;
    }
    if (record['active'] == false) return false;
    return record['active'] == true ||
        const {
          'Present',
          'Interrupted',
          'Lunch Break',
          'Absent',
        }.contains(record['status']?.toString());
  }

  @override
  void dispose() {
    _disposed = true;
    if (_attendanceSubscription != null) {
      unawaited(_attendanceSubscription!.cancel());
    }
    if (_sitesSubscription != null) unawaited(_sitesSubscription!.cancel());
    if (_employeesSubscription != null) {
      unawaited(_employeesSubscription!.cancel());
    }
    if (_notificationsSubscription != null) {
      unawaited(_notificationsSubscription!.cancel());
    }
    for (final subscription in _sessionSubscriptions.values) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
