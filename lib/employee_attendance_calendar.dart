import 'package:flutter/material.dart';

import 'attendance_report_calculator.dart';
import 'attendance_storage.dart';
import 'shift_holiday_storage.dart';

class EmployeeAttendanceCalendar extends StatefulWidget {
  const EmployeeAttendanceCalendar({required this.employeeId, super.key});

  final String employeeId;

  @override
  State<EmployeeAttendanceCalendar> createState() =>
      _EmployeeAttendanceCalendarState();
}

class _EmployeeAttendanceCalendarState
    extends State<EmployeeAttendanceCalendar> {
  static const Color navy = Color(0xFF102B5C);
  static const Color green = Color(0xFF138A63);
  static const Color red = Color(0xFFD43B48);
  static const Color purple = Color(0xFF7C3AED);
  static const Color weekOffColor = Color(0xFFCBD5E1);

  late DateTime visibleMonth;
  late DateTime selectedDate;
  List<Map<String, dynamic>> employeeRecords = [];
  List<HolidayEntry> holidays = [];
  ShiftSchedule? assignedShift;
  EmployeeScheduleReport? monthReport;
  Map<String, ScheduledDayEvaluation> dayEvaluations = {};
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    visibleMonth = DateTime(now.year, now.month);
    selectedDate = DateTime(now.year, now.month, now.day);
    loadRecords();
  }

  Future<void> loadRecords() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });
    try {
      final normalizedId = widget.employeeId.trim().toUpperCase();
      final results = await Future.wait([
        AttendanceStorage.getAttendanceRecords(),
        ShiftHolidayStorage.getEmployeeProfile(normalizedId),
        ShiftHolidayStorage.getShifts(),
        ShiftHolidayStorage.getHolidays(),
      ]);
      final loaded = results[0] as List<Map<String, dynamic>>;
      final profile = results[1] as Map<String, dynamic>?;
      final shifts = results[2] as List<ShiftSchedule>;
      final loadedHolidays = results[3] as List<HolidayEntry>;

      final filteredRecords = loaded
          .where(
            (record) =>
                record['employeeId']?.toString().trim().toUpperCase() ==
                normalizedId,
          )
          .toList();
      final resolvedShift = AttendanceReportCalculator.resolveShiftForEmployee(
        employee: profile,
        shifts: shifts,
      );

      if (!mounted) return;
      setState(() {
        employeeRecords = filteredRecords;
        assignedShift = resolvedShift;
        holidays = loadedHolidays;
        _recomputeMonthReport();
        isLoading = false;
        errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        errorMessage = error.toString();
        isLoading = false;
      });
    }
  }

  void _recomputeMonthReport() {
    final daysInMonth = DateUtils.getDaysInMonth(
      visibleMonth.year,
      visibleMonth.month,
    );
    final start = DateTime(visibleMonth.year, visibleMonth.month, 1);
    final end = DateTime(visibleMonth.year, visibleMonth.month, daysInMonth);
    final report = AttendanceReportCalculator.evaluateEmployeeSchedule(
      employeeId: widget.employeeId,
      records: employeeRecords,
      startDate: start,
      endDate: end,
      shift: assignedShift,
      holidays: holidays,
    );
    monthReport = report;
    dayEvaluations = {
      for (final day in report.days) day.date: day,
    };
  }

  String _dateKey(DateTime date) => AttendanceReportCalculator.dateKey(date);

  ScheduledDayEvaluation? _evaluationFor(DateTime date) =>
      dayEvaluations[_dateKey(date)];

  Color? _statusColor(DateTime date) {
    final evaluation = _evaluationFor(date);
    if (evaluation == null) return null;
    switch (evaluation.status) {
      case ScheduledDayStatus.present:
        return green;
      case ScheduledDayStatus.absent:
        return red;
      case ScheduledDayStatus.holiday:
        return purple;
      case ScheduledDayStatus.weekOff:
        return weekOffColor;
      case ScheduledDayStatus.upcoming:
      case ScheduledDayStatus.unscheduled:
        return null;
    }
  }

  void _changeMonth(int offset) {
    setState(() {
      visibleMonth = DateTime(visibleMonth.year, visibleMonth.month + offset);
      selectedDate = visibleMonth;
      _recomputeMonthReport();
    });
  }

  String _formatTime(Object? value) {
    final parsed = AttendanceReportCalculator.dateTimeFrom(value);
    if (parsed == null) return '--';
    final hour = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
    final minute = parsed.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${parsed.hour >= 12 ? 'PM' : 'AM'}';
  }

  Widget _summaryRow() {
    final report = monthReport;
    if (report == null) return const SizedBox.shrink();

    Widget badge(String label, String value, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '$label: $value',
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (assignedShift != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Shift: ${assignedShift!.name} (${assignedShift!.startTime} - ${assignedShift!.endTime})',
                style: const TextStyle(
                  color: Color(0xFF475569),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              badge('Present', '${report.presentDays}', green),
              badge('Absent', '${report.absentDays}', red),
              if (report.holidayDays > 0)
                badge('Holidays', '${report.holidayDays}', purple),
              if (report.scheduledWorkingDays > 0)
                badge(
                  'Scheduled',
                  '${report.scheduledWorkingDays}',
                  const Color(0xFF2867D8),
                ),
              badge(
                'Hours',
                AttendanceReportCalculator.formatDuration(
                  report.totalWorkingDurationSeconds,
                ),
                navy,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _calendarGrid() {
    final daysInMonth = DateUtils.getDaysInMonth(
      visibleMonth.year,
      visibleMonth.month,
    );
    final firstWeekdayOffset =
        DateTime(visibleMonth.year, visibleMonth.month, 1).weekday - 1;
    final cellCount = ((firstWeekdayOffset + daysInMonth + 6) ~/ 7) * 7;
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Column(
      children: [
        Row(
          children: [
            for (final weekday in weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    weekday,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cellCount,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 1.05,
          ),
          itemBuilder: (context, index) {
            final day = index - firstWeekdayOffset + 1;
            if (day < 1 || day > daysInMonth) {
              return const SizedBox.shrink();
            }

            final date = DateTime(visibleMonth.year, visibleMonth.month, day);
            final selected = DateUtils.isSameDay(date, selectedDate);
            final statusColor = _statusColor(date);
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => selectedDate = date),
              child: Container(
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFFE9F1FF) : null,
                  borderRadius: BorderRadius.circular(10),
                  border: selected
                      ? Border.all(color: const Color(0xFF2867D8))
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$day',
                      style: TextStyle(
                        color: selected ? const Color(0xFF2867D8) : navy,
                        fontWeight: selected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusColor ?? Colors.transparent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _selectedDayDetails() {
    final evaluation = _evaluationFor(selectedDate);
    final summary = evaluation?.attendanceSummary;
    final holiday = evaluation?.holiday;

    if (evaluation == null ||
        (summary == null &&
            evaluation.status == ScheduledDayStatus.unscheduled)) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Text(
          'No attendance record for this date.',
          style: TextStyle(color: Color(0xFF64748B)),
        ),
      );
    }

    late final String status;
    late final Color statusColor;
    switch (evaluation.status) {
      case ScheduledDayStatus.present:
        status = holiday == null ? 'PRESENT' : 'PRESENT (HOLIDAY)';
        statusColor = green;
        break;
      case ScheduledDayStatus.absent:
        status = 'ABSENT';
        statusColor = red;
        break;
      case ScheduledDayStatus.holiday:
        status = 'HOLIDAY';
        statusColor = purple;
        break;
      case ScheduledDayStatus.weekOff:
        status = 'WEEK OFF';
        statusColor = const Color(0xFF64748B);
        break;
      case ScheduledDayStatus.upcoming:
        status = 'UPCOMING';
        statusColor = const Color(0xFF64748B);
        break;
      case ScheduledDayStatus.unscheduled:
        status = 'No attendance status';
        statusColor = const Color(0xFF64748B);
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                status,
                style: TextStyle(
                  color: statusColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              'Daily total: ${AttendanceReportCalculator.formatDuration(evaluation.workingDurationSeconds)}',
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
            ),
          ],
        ),
        if (holiday != null) ...[
          const SizedBox(height: 6),
          Text(
            'Holiday: ${holiday.name}'
            '${(holiday.description?.isNotEmpty ?? false) ? ' — ${holiday.description}' : ''}',
            style: const TextStyle(color: purple, fontSize: 13),
          ),
        ],
        if (evaluation.status == ScheduledDayStatus.absent &&
            (summary == null || summary.records.isEmpty)) ...[
          const SizedBox(height: 6),
          const Text(
            'No check-in recorded on a scheduled working day.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
        ],
        if (summary != null) ...[
          const SizedBox(height: 8),
          for (var index = 0; index < summary.records.length; index++)
            Card(
              margin: const EdgeInsets.only(top: 8),
              color: const Color(0xFFF7F9FC),
              child: ListTile(
                dense: true,
                title: Text(
                  summary.records[index]['projectSiteName']?.toString() ??
                      'Project site unavailable',
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Check-in ${_formatTime(summary.records[index]['checkInTime'])}'
                  ' · Check-out ${_formatTime(summary.records[index]['checkOutTime'])}'
                  '\n${summary.records[index]['status']?.toString() ?? 'Present'}'
                  ' · ${summary.records[index]['checkOutTime'] == null ? '--' : AttendanceReportCalculator.formatDuration(AttendanceReportCalculator.sessionDurationSeconds(summary.records[index]))}',
                ),
              ),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthLabel = '${_monthName(visibleMonth.month)} ${visibleMonth.year}';
    return AlertDialog(
      title: Row(
        children: [
          const Expanded(
            child: Text(
              'Attendance Calendar',
              style: TextStyle(color: navy, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: isLoading ? null : loadRecords,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: isLoading
            ? const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              )
            : errorMessage != null
            ? Text(
                'Unable to load attendance: $errorMessage',
                style: const TextStyle(color: red),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => _changeMonth(-1),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              monthLabel,
                              style: const TextStyle(
                                color: navy,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => _changeMonth(1),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                    _summaryRow(),
                    _calendarGrid(),
                    const SizedBox(height: 10),
                    const Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        _LegendDot(color: green, label: 'Present'),
                        _LegendDot(color: red, label: 'Absent'),
                        _LegendDot(color: purple, label: 'Holiday'),
                        _LegendDot(color: weekOffColor, label: 'Week Off'),
                      ],
                    ),
                    const Divider(height: 24),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${selectedDate.day} ${_monthName(selectedDate.month)} ${selectedDate.year}',
                        style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    _selectedDayDetails(),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  String _monthName(int month) {
    const names = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return names[month - 1];
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
        ),
      ],
    );
  }
}
