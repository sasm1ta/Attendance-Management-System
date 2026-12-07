import 'package:flutter/material.dart';
import 'package:excel/excel.dart' hide Border;

import 'excel_download.dart';
import 'attendance_storage.dart';
import 'attendance_report_calculator.dart';
import 'employee_storage.dart';
import 'shift_holiday_storage.dart';

class AttendanceRecordsPage extends StatefulWidget {
  const AttendanceRecordsPage({super.key});

  @override
  State<AttendanceRecordsPage> createState() => _AttendanceRecordsPageState();
}

class _AttendanceRecordsPageState extends State<AttendanceRecordsPage> {
  List<Map<String, dynamic>> records = [];
  List<Map<String, dynamic>> employees = [];
  List<ShiftSchedule> shifts = [];
  List<HolidayEntry> holidays = [];

  bool isLoading = true;
  String? errorMessage;
  DateTimeRange? reportRange;

  static const Color navy = Color(0xFF102B5C);
  static const Color blue = Color(0xFF2867D8);
  static const Color background = Color(0xFFF3F7FD);
  static const Color muted = Color(0xFF64748B);
  static const Color green = Color(0xFF138A63);
  static const Color red = Color(0xFFD43B48);
  static const Color orange = Color(0xFFF59E0B);

  @override
  void initState() {
    super.initState();
    loadRecords();
  }

  Future<void> loadRecords() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final savedRecords = await AttendanceStorage.getAttendanceRecords();

      final savedEmployees = await EmployeeStorage.getEmployees();
      final savedShifts = await ShiftHolidayStorage.getShifts();
      final savedHolidays = await ShiftHolidayStorage.getHolidays();

      savedRecords.sort((a, b) {
        final aTime = AttendanceReportCalculator.dateTimeFrom(a['checkInTime']);
        final bTime = AttendanceReportCalculator.dateTimeFrom(b['checkInTime']);
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return 1;
        if (bTime == null) return -1;
        return bTime.compareTo(aTime);
      });

      if (!mounted) return;

      setState(() {
        records = savedRecords;
        employees = savedEmployees;
        shifts = savedShifts;
        holidays = savedHolidays;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = e.toString();
        isLoading = false;
      });
    }
  }

  String valueOf(Map<String, dynamic> record, String key) {
    final value = record[key]?.toString().trim();

    if (value == null || value.isEmpty || value == 'null') {
      return '--';
    }

    return value;
  }

  String formatLocation(
    Map<String, dynamic> record, {
    required String latKey,
    required String lngKey,
    required String addressKey,
  }) {
    final lat = record[latKey];
    final lng = record[lngKey];
    if (lat is num && lng is num) {
      return '${lat.toDouble().toStringAsFixed(6)}, ${lng.toDouble().toStringAsFixed(6)}';
    }
    final parsedLat = double.tryParse(lat?.toString() ?? '');
    final parsedLng = double.tryParse(lng?.toString() ?? '');
    if (parsedLat != null && parsedLng != null) {
      return '${parsedLat.toStringAsFixed(6)}, ${parsedLng.toStringAsFixed(6)}';
    }
    return valueOf(record, addressKey);
  }

  String formatTime(Object? value) {
    if (value == null) return '--';

    final dateTime = AttendanceReportCalculator.dateTimeFrom(value);
    if (dateTime == null) return '--';

    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;

    final minute = dateTime.minute.toString().padLeft(2, '0');

    final period = dateTime.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String formatDate(Object? value) {
    if (value == null) return '--';

    final dateTime = AttendanceReportCalculator.dateTimeFrom(value);
    if (dateTime == null) return value.toString();

    return '${dateTime.day.toString().padLeft(2, '0')}/'
        '${dateTime.month.toString().padLeft(2, '0')}/'
        '${dateTime.year}';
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

  String todayKey() {
    final now = DateTime.now();

    return '${now.year}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  String getStatus(Map<String, dynamic> record) {
    final status = valueOf(record, 'status');
    return status == '--' ? 'Present' : status;
  }

  Color getStatusColor(String status) {
    if (status == 'Present') return green;
    if (status == 'Interrupted') return red;
    return blue;
  }

  Future<void> selectReportRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: reportRange,
    );
    if (range != null && mounted) {
      setState(() => reportRange = range);
    }
  }

  void exportExcel() {
    if (reportRange == null) {
      selectReportRange();
      return;
    }

    final excel = Excel.createExcel();
    excel.rename('Sheet1', 'Attendance Report');
    final sheet = excel['Attendance Report'];
    final headers = [
      'Employee ID',
      'Employee Name',
      'Designation',
      'Attendance Date',
      'Project Site',
      'Check-in Time',
      'Check-in Address',
      'Check-out Time',
      'Check-out Address',
      'Session Duration',
      'Daily Working Duration',
      'Attendance Status',
    ];
    sheet.appendRow(headers.map((v) => TextCellValue(v)).toList());

    final start = reportRange!.start;
    final end = reportRange!.end;
    final startKey = AttendanceReportCalculator.dateKey(start);
    final endKey = AttendanceReportCalculator.dateKey(end);
    int row = 2;
    final daySummaries = AttendanceReportCalculator.summarize(records);

    final employeeById = {
      for (final employee in employees)
        employee['employeeId']?.toString().trim().toUpperCase() ?? '': employee,
    };

    final scheduleReports = <String, EmployeeScheduleReport>{};
    for (final employee in employees) {
      final id = employee['employeeId']?.toString().trim().toUpperCase() ?? '';
      if (id.isEmpty) continue;
      final shift = AttendanceReportCalculator.resolveShiftForEmployee(
        employee: employee,
        shifts: shifts,
      );
      scheduleReports[id] = AttendanceReportCalculator.evaluateEmployeeSchedule(
        employeeId: id,
        records: records,
        startDate: start,
        endDate: end,
        shift: shift,
        holidays: holidays,
      );
    }

    for (final record in records) {
      final dateText = AttendanceReportCalculator.dateKey(record['date']);
      if (dateText.isEmpty ||
          dateText.compareTo(startKey) < 0 ||
          dateText.compareTo(endKey) > 0) {
        continue;
      }

      final id = record['employeeId']?.toString().trim().toUpperCase() ?? '--';
      final employee = employeeById[id];
      final name =
          record['employeeName']?.toString() ??
          employee?['employeeName']?.toString() ??
          'Unknown Employee';
      final designation =
          record['designation']?.toString() ??
          employee?['designation']?.toString() ??
          '';
      final daySummary =
          daySummaries[AttendanceReportCalculator.dayKey(id, dateText)];
      final present = daySummary?.isPresent ?? false;
      final absent = daySummary?.isAbsent ?? false;
      final reportStatus = absent
          ? 'ABSENT'
          : present
          ? 'PRESENT'
          : getStatus(record).toUpperCase();

      sheet.appendRow([
        TextCellValue(id),
        TextCellValue(name),
        TextCellValue(designation),
        TextCellValue(dateText),
        TextCellValue(record['projectSiteName']?.toString() ?? ''),
        TextCellValue(formatTime(record['checkInTime'])),
        TextCellValue(record['checkInAddress']?.toString() ?? ''),
        TextCellValue(formatTime(record['checkOutTime'])),
        TextCellValue(record['checkOutAddress']?.toString() ?? ''),
        TextCellValue(
          record['checkOutTime'] == null
              ? '--'
              : AttendanceReportCalculator.formatDuration(
                  AttendanceReportCalculator.sessionDurationSeconds(record),
                ),
        ),
        TextCellValue(
          AttendanceReportCalculator.formatDuration(
            daySummary?.workingDurationSeconds ?? 0,
          ),
        ),
        TextCellValue(reportStatus),
      ]);
      final statusCell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: row - 1),
      );
      statusCell.cellStyle = CellStyle(
        bold: true,
        fontColorHex: absent
            ? ExcelColor.red
            : present
            ? ExcelColor.green
            : ExcelColor.blue,
      );
      row++;
    }

    // Append missed scheduled working days (absent without records)
    for (final employee in employees) {
      final id = employee['employeeId']?.toString().trim().toUpperCase() ?? '';
      if (id.isEmpty) continue;
      final report = scheduleReports[id];
      if (report == null) continue;
      final name = employee['employeeName']?.toString() ?? id;
      final designation = employee['designation']?.toString() ?? '';

      for (final day in report.days) {
        if (day.status == ScheduledDayStatus.absent &&
            (day.attendanceSummary == null ||
                day.attendanceSummary!.records.isEmpty)) {
          sheet.appendRow([
            TextCellValue(id),
            TextCellValue(name),
            TextCellValue(designation),
            TextCellValue(day.date),
            TextCellValue(report.shift?.name ?? '--'),
            TextCellValue('--'),
            TextCellValue('--'),
            TextCellValue('--'),
            TextCellValue('--'),
            TextCellValue('0h 0m'),
            TextCellValue('0h 0m'),
            TextCellValue('ABSENT'),
          ]);
          final statusCell = sheet.cell(
            CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: row - 1),
          );
          statusCell.cellStyle = CellStyle(
            bold: true,
            fontColorHex: ExcelColor.red,
          );
          row++;
        }
      }
    }

    sheet.appendRow(<TextCellValue>[TextCellValue('Employee-wise totals')]);
    for (final employee in employees) {
      final id = employee['employeeId']?.toString().trim().toUpperCase() ?? '';
      final name = employee['employeeName']?.toString() ?? id;
      final report = scheduleReports[id];
      final presentCount = report?.presentDays ?? 0;
      final absentCount = report?.absentDays ?? 0;
      final scheduledCount = report?.scheduledWorkingDays ?? 0;
      final holidayCount = report?.holidayDays ?? 0;
      final totalDuration = AttendanceReportCalculator.formatDuration(
        report?.totalWorkingDurationSeconds ?? 0,
      );
      sheet.appendRow([
        TextCellValue(id),
        TextCellValue(name),
        TextCellValue(
          'Scheduled days: $scheduledCount; '
          'Present days: $presentCount; '
          'Absent days: $absentCount; '
          'Holidays: $holidayCount; '
          'Total duration: $totalDuration',
        ),
      ]);
    }

    final summarySheet = excel['Employee Summary'];
    summarySheet.appendRow(
      [
        'Employee ID',
        'Employee Name',
        'Designation',
        'Shift',
        'Scheduled Days',
        'Present Days',
        'Absent Days',
        'Holidays',
        'Week Offs',
        'Total Working Duration',
        'Attendance %',
      ].map((h) => TextCellValue(h)).toList(),
    );
    for (final employee in employees) {
      final id = employee['employeeId']?.toString().trim().toUpperCase() ?? '';
      if (id.isEmpty) continue;
      final name = employee['employeeName']?.toString() ?? id;
      final designation = employee['designation']?.toString() ?? '';
      final report = scheduleReports[id];
      summarySheet.appendRow([
        TextCellValue(id),
        TextCellValue(name),
        TextCellValue(designation),
        TextCellValue(report?.shift?.name ?? 'Unassigned'),
        IntCellValue(report?.scheduledWorkingDays ?? 0),
        IntCellValue(report?.presentDays ?? 0),
        IntCellValue(report?.absentDays ?? 0),
        IntCellValue(report?.holidayDays ?? 0),
        IntCellValue(report?.weekOffDays ?? 0),
        TextCellValue(
          AttendanceReportCalculator.formatDuration(
            report?.totalWorkingDurationSeconds ?? 0,
          ),
        ),
        TextCellValue(
          report == null || report.scheduledWorkingDays == 0
              ? '--'
              : '${report.attendancePercentage.toStringAsFixed(1)}%',
        ),
      ]);
    }

    final bytes = excel.encode();
    if (bytes == null) return;
    downloadExcelFile(bytes, 'attendance_report.xlsx');
  }

  Widget buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE3EAF4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 25),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(title, style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildSectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 16),
      child: Row(
        children: [
          Icon(icon, color: blue, size: 25),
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

  Widget buildDetail({
    required IconData icon,
    required String label,
    required String value,
    Color color = muted,
  }) {
    return SizedBox(
      width: 300,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12, right: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: TextStyle(
                      color: color == muted ? navy : color,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildRecordCard(Map<String, dynamic> record, {bool previous = false}) {
    final status = getStatus(record);
    final statusColor = getStatusColor(status);

    final employeeName = valueOf(record, 'employeeName') == '--'
        ? 'Unknown Employee'
        : valueOf(record, 'employeeName');

    final employeeId = valueOf(record, 'employeeId');
    final designation = valueOf(record, 'designation');

    final date = formatDate(record['date']);

    final checkIn = formatTime(record['checkInTime']);

    final checkOut = formatTime(record['checkOutTime']);

    final rawWorkingDuration = valueOf(record, 'workingDuration');
    final displayWorkingDuration =
        rawWorkingDuration == '--' && record['checkOutTime'] != null
        ? AttendanceReportCalculator.formatDuration(
            AttendanceReportCalculator.sessionDurationSeconds(record),
          )
        : rawWorkingDuration;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE3EAF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: statusColor.withOpacity(0.10),
                child: Icon(
                  previous
                      ? Icons.history_rounded
                      : status == 'Interrupted'
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_rounded,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      employeeName,
                      style: const TextStyle(
                        color: navy,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Employee ID: $employeeId'
                      '${designation == '--' ? '' : ' — $designation'}',
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 12),

          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              buildDetail(
                icon: Icons.calendar_today_outlined,
                label: 'DATE',
                value: date,
              ),

              buildDetail(
                icon: Icons.location_city_rounded,
                label: 'PROJECT SITE NAME',
                value: valueOf(record, 'projectSiteName'),
              ),

              buildDetail(
                icon: Icons.login_rounded,
                label: 'CHECK-IN TIME',
                value: checkIn,
              ),

              buildDetail(
                icon: Icons.place_outlined,
                label: 'CHECK-IN LOCATION',
                value: formatLocation(
                  record,
                  latKey: 'checkInLatitude',
                  lngKey: 'checkInLongitude',
                  addressKey: 'checkInAddress',
                ),
              ),

              buildDetail(
                icon: Icons.logout_rounded,
                label: 'CHECK-OUT TIME',
                value: checkOut,
              ),

              buildDetail(
                icon: Icons.place_rounded,
                label: 'CHECK-OUT LOCATION',
                value: formatLocation(
                  record,
                  latKey: 'checkOutLatitude',
                  lngKey: 'checkOutLongitude',
                  addressKey: 'checkOutAddress',
                ),
              ),

              buildDetail(
                icon: Icons.timer_outlined,
                label: 'TOTAL WORKING DURATION',
                value: displayWorkingDuration,
                color: green,
              ),

              buildDetail(
                icon: Icons.verified_outlined,
                label: 'ATTENDANCE STATUS',
                value: status,
                color: statusColor,
              ),
            ],
          ),

          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () async {
              final history = await AttendanceStorage.getLocationHistory(
                employeeId: employeeId,
                date: AttendanceReportCalculator.dateKey(record['date']),
                attendanceParentId:
                    record['attendanceParentId']?.toString() ??
                        record['parentDocId']?.toString(),
              );
              if (!mounted) return;
              showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Location History'),
                  content: SizedBox(
                    width: 700,
                    height: 420,
                    child: history.isEmpty
                        ? const Center(
                            child: Text('No location pings recorded'),
                          )
                        : ListView.builder(
                            itemCount: history.length,
                            itemBuilder: (_, index) {
                              final ping = history[index];
                              final outside = ping['insideRegion'] == false;
                              return ListTile(
                                leading: Icon(
                                  outside
                                      ? Icons.warning_amber_rounded
                                      : Icons.location_on_rounded,
                                  color: outside ? red : green,
                                ),
                                title: Text(
                                  ping['address']?.toString() ??
                                      'Address unavailable',
                                ),
                                subtitle: Text(
                                  '${_formatPingDateTime(ping['timestamp'])}\n'
                                  '${ping['latitude'] ?? ''}, '
                                  '${ping['longitude'] ?? ''} '
                                  '(${ping['accuracy'] ?? '--'} m)'
                                  '${outside ? '\nOutside permitted region' : ''}',
                                ),
                              );
                            },
                          ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.timeline_rounded),
            label: const Text('View Location History'),
          ),

          if (status == 'Interrupted') ...[
            const Divider(),
            buildDetail(
              icon: Icons.warning_amber_rounded,
              label: 'INTERRUPTED AT',
              value: formatTime(record['interruptedAt']?.toString()),
              color: red,
            ),
          ],
        ],
      ),
    );
  }

  Widget buildPendingCard(Map<String, dynamic> employee) {
    final employeeName =
        employee['employeeName']?.toString() ?? 'Unknown Employee';

    final employeeId = employee['employeeId']?.toString() ?? '--';
    final designation = employee['designation']?.toString().trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE3EAF4)),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: Color(0xFFFFF3DF),
            child: Icon(Icons.schedule_rounded, color: orange),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  employeeName,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'ID: $employeeId'
                  '${designation == null || designation.isEmpty ? '' : ' — $designation'}',
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ],
            ),
          ),
          const Flexible(
            child: Text(
              'Not Checked In',
              textAlign: TextAlign.end,
              style: TextStyle(
                color: orange,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildEmptyMessage(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EAF4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, style: const TextStyle(color: muted)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = todayKey();

    final todayRecords = records
        .where(
          (record) =>
              AttendanceReportCalculator.dateKey(record['date']) == today,
        )
        .toList();

    final checkedInIds = todayRecords
        .map((record) => record['employeeId']?.toString() ?? '')
        .toSet();

    final notCheckedIn = employees.where((employee) {
      final id = employee['employeeId']?.toString() ?? '';
      return !checkedInIds.contains(id);
    }).toList();

    final presentCount = employees.length - notCheckedIn.length;
    final interruptedCount = todayRecords
        .where((record) => getStatus(record) == 'Interrupted')
        .length;

    final previousRecords = records
        .where(
          (record) =>
              AttendanceReportCalculator.dateKey(record['date']) != today,
        )
        .toList();

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: navy),
        title: const Text(
          'Attendance Records',
          style: TextStyle(color: navy, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            onPressed: selectReportRange,
            icon: const Icon(Icons.date_range_rounded),
            tooltip: 'Select Report Date Range',
          ),
          IconButton(
            onPressed: isLoading ? null : exportExcel,
            icon: const Icon(Icons.download_rounded),
            tooltip: 'Export Excel Report',
          ),
          IconButton(
            onPressed: isLoading ? null : loadRecords,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Records',
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Error: $errorMessage',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: loadRecords,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Attendance Overview',
                            style: TextStyle(
                              color: navy,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 8),

                          const Text(
                            'Track employee attendance and check-in activity.',
                            style: TextStyle(color: muted, fontSize: 14),
                          ),

                          const SizedBox(height: 25),

                          Wrap(
                            spacing: 14,
                            runSpacing: 14,
                            children: [
                              buildStatCard(
                                title: 'Total Employees',
                                value: '${employees.length}',
                                icon: Icons.groups_rounded,
                                color: blue,
                              ),
                              buildStatCard(
                                title: 'Present Today',
                                value: '$presentCount',
                                icon: Icons.check_circle_rounded,
                                color: green,
                              ),
                              buildStatCard(
                                title: 'Not Checked In',
                                value: '${notCheckedIn.length}',
                                icon: Icons.schedule_rounded,
                                color: orange,
                              ),
                              buildStatCard(
                                title: 'Interrupted',
                                value: '$interruptedCount',
                                icon: Icons.warning_rounded,
                                color: red,
                              ),
                            ],
                          ),

                          const SizedBox(height: 30),

                          buildSectionTitle(
                            "Today's Attendance",
                            Icons.today_rounded,
                          ),

                          if (todayRecords.isEmpty)
                            buildEmptyMessage(
                              'No employees have checked in today.',
                            ),

                          ...todayRecords.map(
                            (record) => buildRecordCard(record),
                          ),

                          const SizedBox(height: 25),

                          buildSectionTitle(
                            'Not Checked In Today',
                            Icons.schedule_rounded,
                          ),

                          if (notCheckedIn.isEmpty)
                            buildEmptyMessage('No pending employee check-ins.'),

                          ...notCheckedIn.map(
                            (employee) => buildPendingCard(employee),
                          ),

                          const SizedBox(height: 25),

                          buildSectionTitle(
                            'Previous Attendance Records',
                            Icons.history_rounded,
                          ),

                          if (previousRecords.isEmpty)
                            buildEmptyMessage('No previous records available.'),

                          ...previousRecords.map(
                            (record) => buildRecordCard(record, previous: true),
                          ),

                          const SizedBox(height: 30),

                          const Center(
                            child: Text(
                              'GPS-Based Attendance Management System',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
