import 'package:cloud_firestore/cloud_firestore.dart';

class ShiftSchedule {
  const ShiftSchedule({
    required this.id,
    required this.name,
    required this.startTime,
    required this.endTime,
    required this.workingDays,
    this.effectiveFrom,
    this.isDefault = false,
    this.active = true,
  });

  final String id;
  final String name;
  final String startTime;
  final String endTime;
  final Set<int> workingDays;
  final String? effectiveFrom;
  final bool isDefault;
  final bool active;

  factory ShiftSchedule.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawDays = map['workingDays'];
    final parsedDays = <int>{};
    if (rawDays is Iterable) {
      for (final item in rawDays) {
        final day = item is num
            ? item.toInt()
            : int.tryParse(item?.toString() ?? '');
        if (day != null && day >= 1 && day <= 7) {
          parsedDays.add(day);
        }
      }
    }
    return ShiftSchedule(
      id: (id ?? map['id']?.toString() ?? '').trim(),
      name: (map['name']?.toString().trim().isNotEmpty ?? false)
          ? map['name'].toString().trim()
          : 'General Shift',
      startTime: map['startTime']?.toString().trim() ?? '09:00',
      endTime: map['endTime']?.toString().trim() ?? '18:00',
      workingDays: parsedDays.isEmpty ? {1, 2, 3, 4, 5} : parsedDays,
      effectiveFrom: _normalizedDateOrNull(map['effectiveFrom']),
      isDefault: map['isDefault'] == true,
      active: map['active'] != false,
    );
  }

  static String? _normalizedDateOrNull(Object? value) {
    final key = AttendanceReportCalculator.dateKey(value);
    return key.isEmpty ? null : key;
  }

  Map<String, dynamic> toMap() {
    final sortedDays = workingDays.toList()..sort();
    return {
      'id': id,
      'name': name,
      'startTime': startTime,
      'endTime': endTime,
      'workingDays': sortedDays,
      if (effectiveFrom != null && effectiveFrom!.isNotEmpty)
        'effectiveFrom': effectiveFrom,
      'isDefault': isDefault,
      'active': active,
    };
  }

  bool isWithinEffectiveWindow(DateTime date) {
    if (effectiveFrom == null || effectiveFrom!.isEmpty) return true;
    final key = AttendanceReportCalculator.dateKey(date);
    return key.compareTo(effectiveFrom!) >= 0;
  }

  bool isWorkingDay(DateTime date) =>
      active &&
      isWithinEffectiveWindow(date) &&
      workingDays.contains(date.weekday);
}

class HolidayEntry {
  const HolidayEntry({
    required this.id,
    required this.date,
    required this.name,
    this.description,
    this.active = true,
  });

  final String id;
  final String date;
  final String name;
  final String? description;
  final bool active;

  factory HolidayEntry.fromMap(Map<String, dynamic> map, {String? id}) {
    final parsedDate = AttendanceReportCalculator.dateKey(map['date'] ?? id);
    return HolidayEntry(
      id: (id ?? map['id']?.toString() ?? parsedDate).trim(),
      date: parsedDate,
      name: (map['name']?.toString().trim().isNotEmpty ?? false)
          ? map['name'].toString().trim()
          : 'Holiday',
      description: map['description']?.toString().trim(),
      active: map['active'] != false,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'date': date,
    'name': name,
    if (description != null && description!.isNotEmpty)
      'description': description,
    'active': active,
  };
}

enum ScheduledDayStatus {
  present,
  absent,
  holiday,
  weekOff,
  upcoming,
  unscheduled,
}

class ScheduledDayEvaluation {
  const ScheduledDayEvaluation({
    required this.date,
    required this.status,
    this.attendanceSummary,
    this.holiday,
    this.shift,
    required this.isScheduledWorkday,
    required this.workingDurationSeconds,
  });

  final String date;
  final ScheduledDayStatus status;
  final AttendanceDaySummary? attendanceSummary;
  final HolidayEntry? holiday;
  final ShiftSchedule? shift;
  final bool isScheduledWorkday;
  final int workingDurationSeconds;
}

class EmployeeScheduleReport {
  const EmployeeScheduleReport({
    required this.employeeId,
    this.shift,
    required this.days,
    required this.scheduledWorkingDays,
    required this.presentDays,
    required this.absentDays,
    required this.holidayDays,
    required this.weekOffDays,
    required this.totalWorkingDurationSeconds,
  });

  final String employeeId;
  final ShiftSchedule? shift;
  final List<ScheduledDayEvaluation> days;
  final int scheduledWorkingDays;
  final int presentDays;
  final int absentDays;
  final int holidayDays;
  final int weekOffDays;
  final int totalWorkingDurationSeconds;

  double get attendancePercentage => scheduledWorkingDays == 0
      ? 0.0
      : (presentDays / scheduledWorkingDays) * 100.0;
}

class AttendanceDaySummary {
  const AttendanceDaySummary({
    required this.employeeId,
    required this.date,
    required this.records,
    required this.isPresent,
    required this.isAbsent,
    required this.workingDurationSeconds,
  });

  final String employeeId;
  final String date;
  final List<Map<String, dynamic>> records;
  final bool isPresent;
  final bool isAbsent;
  final int workingDurationSeconds;
}

class AttendanceReportCalculator {
  static DateTime? dateTimeFrom(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.tryParse(value?.toString() ?? '');
  }

  static String dateKey(Object? value) {
    final parsed = dateTimeFrom(value);
    if (value is Timestamp || value is DateTime) {
      if (parsed == null) return '';
      return '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}-'
          '${parsed.day.toString().padLeft(2, '0')}';
    }

    final text = value?.toString() ?? '';
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) {
      return text.substring(0, 10);
    }
    if (parsed == null) return '';
    return '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}-'
        '${parsed.day.toString().padLeft(2, '0')}';
  }

  static String dayKey(String employeeId, String date) =>
      '$employeeId\u0000$date';

  static Map<String, AttendanceDaySummary> summarize(
    Iterable<Map<String, dynamic>> records,
  ) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    final employeeIds = <String, String>{};
    final dates = <String, String>{};

    for (final record in records) {
      final employeeId =
          record['employeeId']?.toString().trim().toUpperCase() ?? '';
      final date = dateKey(record['date']);
      if (employeeId.isEmpty || date.isEmpty) continue;
      final key = dayKey(employeeId, date);
      grouped.putIfAbsent(key, () => []).add(record);
      employeeIds[key] = employeeId;
      dates[key] = date;
    }

    return {
      for (final entry in grouped.entries)
        entry.key: _summarizeDay(
          employeeIds[entry.key]!,
          dates[entry.key]!,
          entry.value,
        ),
    };
  }

  static ShiftSchedule? resolveShiftForEmployee({
    required Map<String, dynamic>? employee,
    required Iterable<ShiftSchedule> shifts,
  }) {
    final activeShifts = shifts.where((shift) => shift.active).toList();
    if (activeShifts.isEmpty) return null;

    final assignedShiftId = employee?['shiftId']?.toString().trim();
    if (assignedShiftId != null && assignedShiftId.isNotEmpty) {
      for (final shift in activeShifts) {
        if (shift.id == assignedShiftId) return shift;
      }
    }

    for (final shift in activeShifts) {
      if (shift.isDefault) return shift;
    }
    return null;
  }

  static EmployeeScheduleReport evaluateEmployeeSchedule({
    required String employeeId,
    required Iterable<Map<String, dynamic>> records,
    required DateTime startDate,
    required DateTime endDate,
    ShiftSchedule? shift,
    Iterable<HolidayEntry> holidays = const [],
    DateTime? today,
  }) {
    final normalizedEmployeeId = employeeId.trim().toUpperCase();
    final employeeRecords = records.where(
      (record) =>
          record['employeeId']?.toString().trim().toUpperCase() ==
          normalizedEmployeeId,
    );
    final summaries = summarize(employeeRecords);
    final holidayByDate = <String, HolidayEntry>{};
    for (final holiday in holidays) {
      if (holiday.active && holiday.date.isNotEmpty) {
        holidayByDate[holiday.date] = holiday;
      }
    }

    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final endDay = DateTime(endDate.year, endDate.month, endDate.day);
    final referenceToday = today ?? DateTime.now();
    final todayDay = DateTime(
      referenceToday.year,
      referenceToday.month,
      referenceToday.day,
    );

    final evaluations = <ScheduledDayEvaluation>[];
    int scheduledWorkingDays = 0;
    int presentDays = 0;
    int absentDays = 0;
    int holidayDays = 0;
    int weekOffDays = 0;
    int totalWorkingDurationSeconds = 0;

    for (
      var current = startDay;
      !current.isAfter(endDay);
      current = current.add(const Duration(days: 1))
    ) {
      final key = dateKey(current);
      final summary = summaries[dayKey(normalizedEmployeeId, key)];
      final holiday = holidayByDate[key];
      final isAfterToday = current.isAfter(todayDay);
      final inEffectiveWindow =
          shift != null && shift.active && shift.isWithinEffectiveWindow(current);
      final isScheduledWorkday =
          inEffectiveWindow &&
          shift.workingDays.contains(current.weekday) &&
          holiday == null;

      if (summary != null && (summary.isAbsent || summary.isPresent)) {
        if (isScheduledWorkday && !isAfterToday) {
          scheduledWorkingDays++;
        }
        if (summary.isAbsent) {
          absentDays++;
          evaluations.add(
            ScheduledDayEvaluation(
              date: key,
              status: ScheduledDayStatus.absent,
              attendanceSummary: summary,
              holiday: holiday,
              shift: shift,
              isScheduledWorkday: isScheduledWorkday,
              workingDurationSeconds: summary.workingDurationSeconds,
            ),
          );
        } else {
          presentDays++;
          totalWorkingDurationSeconds += summary.workingDurationSeconds;
          evaluations.add(
            ScheduledDayEvaluation(
              date: key,
              status: ScheduledDayStatus.present,
              attendanceSummary: summary,
              holiday: holiday,
              shift: shift,
              isScheduledWorkday: isScheduledWorkday,
              workingDurationSeconds: summary.workingDurationSeconds,
            ),
          );
        }
        continue;
      }

      if (holiday != null) {
        holidayDays++;
        evaluations.add(
          ScheduledDayEvaluation(
            date: key,
            status: ScheduledDayStatus.holiday,
            attendanceSummary: summary,
            holiday: holiday,
            shift: shift,
            isScheduledWorkday: false,
            workingDurationSeconds: 0,
          ),
        );
      } else if (isAfterToday) {
        evaluations.add(
          ScheduledDayEvaluation(
            date: key,
            status: ScheduledDayStatus.upcoming,
            attendanceSummary: summary,
            shift: shift,
            isScheduledWorkday: isScheduledWorkday,
            workingDurationSeconds: 0,
          ),
        );
      } else if (!inEffectiveWindow) {
        evaluations.add(
          ScheduledDayEvaluation(
            date: key,
            status: ScheduledDayStatus.unscheduled,
            attendanceSummary: summary,
            shift: shift,
            isScheduledWorkday: false,
            workingDurationSeconds: 0,
          ),
        );
      } else if (!shift.workingDays.contains(current.weekday)) {
        weekOffDays++;
        evaluations.add(
          ScheduledDayEvaluation(
            date: key,
            status: ScheduledDayStatus.weekOff,
            attendanceSummary: summary,
            shift: shift,
            isScheduledWorkday: false,
            workingDurationSeconds: 0,
          ),
        );
      } else {
        scheduledWorkingDays++;
        absentDays++;
        evaluations.add(
          ScheduledDayEvaluation(
            date: key,
            status: ScheduledDayStatus.absent,
            attendanceSummary: summary,
            shift: shift,
            isScheduledWorkday: true,
            workingDurationSeconds: 0,
          ),
        );
      }
    }

    return EmployeeScheduleReport(
      employeeId: normalizedEmployeeId,
      shift: shift,
      days: List.unmodifiable(evaluations),
      scheduledWorkingDays: scheduledWorkingDays,
      presentDays: presentDays,
      absentDays: absentDays,
      holidayDays: holidayDays,
      weekOffDays: weekOffDays,
      totalWorkingDurationSeconds: totalWorkingDurationSeconds,
    );
  }

  static AttendanceDaySummary _summarizeDay(
    String employeeId,
    String date,
    List<Map<String, dynamic>> records,
  ) {
    final isAbsent = records.any(_isExplicitlyAbsent);
    final hasAttendance = records.any((record) {
      if (record['checkInTime'] != null) return true;
      final status = record['status']?.toString().toLowerCase();
      return status == 'present' ||
          status == 'completed' ||
          status == 'interrupted' ||
          status == 'lunch break';
    });
    final workingDurationSeconds = records.fold<int>(
      0,
      (total, record) => total + sessionDurationSeconds(record),
    );

    return AttendanceDaySummary(
      employeeId: employeeId,
      date: date,
      records: List.unmodifiable(records),
      isPresent: !isAbsent && hasAttendance,
      isAbsent: isAbsent,
      workingDurationSeconds: workingDurationSeconds,
    );
  }

  static bool _isExplicitlyAbsent(Map<String, dynamic> record) {
    return record['dayAbsentForLunch'] == true ||
        record['dayStatus']?.toString().toLowerCase() == 'absent' ||
        record['status']?.toString().toLowerCase() == 'absent';
  }

  static int sessionDurationSeconds(Map<String, dynamic> record) {
    if (record['checkOutTime'] == null) return 0;

    final savedSeconds = record['workingDurationSeconds'];
    if (savedSeconds is num && savedSeconds >= 0) {
      return savedSeconds.toInt();
    }

    final durationText = record['workingDuration']?.toString() ?? '';
    final hours = RegExp(
      r'(\d+)\s*h',
      caseSensitive: false,
    ).firstMatch(durationText);
    final minutes = RegExp(
      r'(\d+)\s*m',
      caseSensitive: false,
    ).firstMatch(durationText);
    if (hours != null || minutes != null) {
      return (int.tryParse(hours?.group(1) ?? '0') ?? 0) * 3600 +
          (int.tryParse(minutes?.group(1) ?? '0') ?? 0) * 60;
    }

    final checkIn = dateTimeFrom(record['checkInTime']);
    final checkOut = dateTimeFrom(record['checkOutTime']);
    if (checkIn == null || checkOut == null || checkOut.isBefore(checkIn)) {
      return 0;
    }
    return checkOut.difference(checkIn).inSeconds;
  }

  static String formatDuration(int seconds) {
    final totalMinutes = seconds ~/ 60;
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    return '${hours}h ${minutes}m';
  }
}
