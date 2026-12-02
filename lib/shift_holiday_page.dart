import 'package:flutter/material.dart';

import 'attendance_report_calculator.dart';
import 'employee_storage.dart';
import 'shift_holiday_storage.dart';

class ShiftHolidayPage extends StatefulWidget {
  const ShiftHolidayPage({super.key});

  @override
  State<ShiftHolidayPage> createState() => _ShiftHolidayPageState();
}

class _ShiftHolidayPageState extends State<ShiftHolidayPage> {
  static const Color navy = Color(0xFF102B5C);
  static const Color blue = Color(0xFF2867D8);
  static const Color background = Color(0xFFF3F7FD);
  static const Color green = Color(0xFF138A63);
  static const Color purple = Color(0xFF7C3AED);
  static const Color muted = Color(0xFF64748B);

  static const Map<int, String> _weekdayNames = {
    1: 'Mon',
    2: 'Tue',
    3: 'Wed',
    4: 'Thu',
    5: 'Fri',
    6: 'Sat',
    7: 'Sun',
  };

  List<ShiftSchedule> shifts = [];
  List<HolidayEntry> holidays = [];
  List<Map<String, dynamic>> employees = [];
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    loadData();
  }

  Future<void> loadData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });
    try {
      final loadedShifts = await ShiftHolidayStorage.getShifts();
      final loadedHolidays = await ShiftHolidayStorage.getHolidays();
      final loadedEmployees = await EmployeeStorage.getEmployees();
      loadedEmployees.sort(
        (a, b) => (a['employeeName']?.toString() ?? '').toLowerCase().compareTo(
          (b['employeeName']?.toString() ?? '').toLowerCase(),
        ),
      );
      if (!mounted) return;
      setState(() {
        shifts = loadedShifts;
        holidays = loadedHolidays;
        employees = loadedEmployees;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        errorMessage = error.toString();
        isLoading = false;
      });
    }
  }

  void _showMessage(String message, {bool success = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? green : null,
      ),
    );
  }

  String _formatWorkingDays(Set<int> days) {
    final sorted = days.toList()..sort();
    return sorted.map((d) => _weekdayNames[d] ?? '').join(', ');
  }

  Future<void> _openShiftDialog({ShiftSchedule? existing}) async {
    final nameController = TextEditingController(
      text: existing?.name ?? (shifts.isEmpty ? 'General Shift' : ''),
    );
    final startController = TextEditingController(
      text: existing?.startTime ?? '09:00',
    );
    final endController = TextEditingController(
      text: existing?.endTime ?? '18:00',
    );
    final selectedDays = Set<int>.from(
      existing?.workingDays ?? {1, 2, 3, 4, 5},
    );
    String effectiveFrom =
        existing?.effectiveFrom ??
        AttendanceReportCalculator.dateKey(DateTime.now());
    bool isDefault = existing?.isDefault ?? shifts.isEmpty;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Work Shift' : 'Edit Work Shift'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Shift Name',
                      hintText: 'e.g. General Shift',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: startController,
                          decoration: const InputDecoration(
                            labelText: 'Start Time (HH:mm)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: endController,
                          decoration: const InputDecoration(
                            labelText: 'End Time (HH:mm)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Scheduled Working Days',
                    style: TextStyle(fontWeight: FontWeight.w600, color: navy),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final entry in _weekdayNames.entries)
                        FilterChip(
                          label: Text(entry.value),
                          selected: selectedDays.contains(entry.key),
                          onSelected: (selected) {
                            setDialogState(() {
                              if (selected) {
                                selectedDays.add(entry.key);
                              } else {
                                selectedDays.remove(entry.key);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Effective From: $effectiveFrom',
                          style: const TextStyle(color: muted),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final initial =
                              DateTime.tryParse(effectiveFrom) ??
                              DateTime.now();
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate: initial,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              effectiveFrom =
                                  AttendanceReportCalculator.dateKey(picked);
                            });
                          }
                        },
                        icon: const Icon(Icons.date_range_rounded),
                        label: const Text('Change'),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Default shift for unassigned employees'),
                    value: isDefault,
                    onChanged: (value) {
                      setDialogState(() => isDefault = value);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty || selectedDays.isEmpty) {
                  _showMessage('Enter shift name and at least one working day.');
                  return;
                }
                final shift = ShiftSchedule(
                  id: existing?.id ?? '',
                  name: name,
                  startTime: startController.text.trim().isEmpty
                      ? '09:00'
                      : startController.text.trim(),
                  endTime: endController.text.trim().isEmpty
                      ? '18:00'
                      : endController.text.trim(),
                  workingDays: selectedDays,
                  effectiveFrom: effectiveFrom,
                  isDefault: isDefault,
                  active: true,
                );
                await ShiftHolidayStorage.saveShift(shift);
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Save Shift'),
            ),
          ],
        ),
      ),
    );

    nameController.dispose();
    startController.dispose();
    endController.dispose();

    if (saved == true) {
      _showMessage('Shift saved successfully.', success: true);
      await loadData();
    }
  }

  Future<void> _openHolidayDialog() async {
    final nameController = TextEditingController();
    final descController = TextEditingController();
    DateTime selectedDate = DateTime.now();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Add Holiday'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Date: ${AttendanceReportCalculator.dateKey(selectedDate)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: navy,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(
                            const Duration(days: 730),
                          ),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded),
                      label: const Text('Pick Date'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Holiday Name',
                    hintText: 'e.g. Independence Day',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) {
                  _showMessage('Please enter a holiday name.');
                  return;
                }
                final dateStr = AttendanceReportCalculator.dateKey(selectedDate);
                await ShiftHolidayStorage.saveHoliday(
                  HolidayEntry(
                    id: dateStr,
                    date: dateStr,
                    name: name,
                    description: descController.text.trim(),
                  ),
                );
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Save Holiday'),
            ),
          ],
        ),
      ),
    );

    nameController.dispose();
    descController.dispose();

    if (saved == true) {
      _showMessage('Holiday saved successfully.', success: true);
      await loadData();
    }
  }

  Future<void> _deleteShift(ShiftSchedule shift) async {
    try {
      await ShiftHolidayStorage.deleteShift(shift.id);
      _showMessage('Shift deleted.');
      await loadData();
    } catch (error) {
      _showMessage('Unable to delete shift: $error');
    }
  }

  Future<void> _deleteHoliday(HolidayEntry holiday) async {
    try {
      await ShiftHolidayStorage.deleteHoliday(holiday.id);
      _showMessage('Holiday deleted.');
      await loadData();
    } catch (error) {
      _showMessage('Unable to delete holiday: $error');
    }
  }

  Future<void> _assignShift(String employeeId, String? shiftId) async {
    String? shiftName;
    if (shiftId != null) {
      for (final shift in shifts) {
        if (shift.id == shiftId) {
          shiftName = shift.name;
          break;
        }
      }
    }
    try {
      await ShiftHolidayStorage.assignEmployeeShift(
        employeeId: employeeId,
        shiftId: shiftId,
        shiftName: shiftName,
      );
      _showMessage('Shift updated for $employeeId.', success: true);
      await loadData();
    } catch (error) {
      _showMessage('Unable to assign shift: $error');
    }
  }

  Widget _sectionHeader({
    required String title,
    required IconData icon,
    required String actionLabel,
    required VoidCallback onAction,
    Color color = blue,
  }) {
    return Row(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: navy,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        ElevatedButton.icon(
          onPressed: onAction,
          icon: const Icon(Icons.add),
          label: Text(actionLabel),
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _emptyCard(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EAF4)),
      ),
      child: Text(text, style: const TextStyle(color: muted)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: navy),
        title: const Text(
          'Shift & Holiday Management',
          style: TextStyle(color: navy, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: isLoading ? null : loadData,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : errorMessage != null
          ? Center(child: Text('Error: $errorMessage'))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Configure work schedules and company holidays for accurate scheduled-day attendance calculations.',
                        style: TextStyle(color: muted, fontSize: 14),
                      ),
                      const SizedBox(height: 24),

                      _sectionHeader(
                        title: 'Work Shifts',
                        icon: Icons.schedule_rounded,
                        actionLabel: 'Add Shift',
                        onAction: () => _openShiftDialog(),
                      ),
                      const SizedBox(height: 12),
                      if (shifts.isEmpty)
                        _emptyCard(
                          'No shifts configured yet. Add a shift to enable scheduled working-day absence tracking.',
                        )
                      else
                        for (final shift in shifts)
                          Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            color: Colors.white,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFE9F1FF),
                                child: const Icon(
                                  Icons.work_history_rounded,
                                  color: blue,
                                ),
                              ),
                              title: Row(
                                children: [
                                  Text(
                                    shift.name,
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (shift.isDefault) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: green.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        'Default',
                                        style: TextStyle(
                                          color: green,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                '${shift.startTime} – ${shift.endTime} · '
                                '${_formatWorkingDays(shift.workingDays)}'
                                '${shift.effectiveFrom != null ? ' · From ${shift.effectiveFrom}' : ''}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Edit Shift',
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () =>
                                        _openShiftDialog(existing: shift),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete Shift',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.red,
                                    ),
                                    onPressed: () => _deleteShift(shift),
                                  ),
                                ],
                              ),
                            ),
                          ),

                      const SizedBox(height: 28),

                      _sectionHeader(
                        title: 'Holidays',
                        icon: Icons.celebration_rounded,
                        actionLabel: 'Add Holiday',
                        color: purple,
                        onAction: _openHolidayDialog,
                      ),
                      const SizedBox(height: 12),
                      if (holidays.isEmpty)
                        _emptyCard('No holidays configured yet.')
                      else
                        for (final holiday in holidays)
                          Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            color: Colors.white,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFF3EEFF),
                                child: const Icon(
                                  Icons.event_available_rounded,
                                  color: purple,
                                ),
                              ),
                              title: Text(
                                holiday.name,
                                style: const TextStyle(
                                  color: navy,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '${holiday.date}'
                                '${(holiday.description?.isNotEmpty ?? false) ? ' · ${holiday.description}' : ''}',
                              ),
                              trailing: IconButton(
                                tooltip: 'Delete Holiday',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                onPressed: () => _deleteHoliday(holiday),
                              ),
                            ),
                          ),

                      const SizedBox(height: 28),

                      const Row(
                        children: [
                          Icon(Icons.groups_rounded, color: blue, size: 24),
                          SizedBox(width: 10),
                          Text(
                            'Employee Shift Assignments',
                            style: TextStyle(
                              color: navy,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (employees.isEmpty)
                        _emptyCard('No registered employees found.')
                      else
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFE3EAF4),
                            ),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < employees.length; i++) ...[
                                ListTile(
                                  title: Text(
                                    employees[i]['employeeName']?.toString() ??
                                        'Employee',
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    employees[i]['employeeId']?.toString() ??
                                        '',
                                  ),
                                  trailing: SizedBox(
                                    width: 220,
                                    child: DropdownButtonFormField<String?>(
                                      initialValue: shifts.any(
                                        (s) =>
                                            s.id ==
                                            employees[i]['shiftId']?.toString(),
                                      )
                                          ? employees[i]['shiftId']?.toString()
                                          : null,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        border: OutlineInputBorder(),
                                      ),
                                      items: [
                                        const DropdownMenuItem<String?>(
                                          value: null,
                                          child: Text('Use Default Shift'),
                                        ),
                                        for (final shift in shifts)
                                          DropdownMenuItem<String?>(
                                            value: shift.id,
                                            child: Text(shift.name),
                                          ),
                                      ],
                                      onChanged: (value) {
                                        final id =
                                            employees[i]['employeeId']
                                                ?.toString() ??
                                            '';
                                        if (id.isNotEmpty) {
                                          _assignShift(id, value);
                                        }
                                      },
                                    ),
                                  ),
                                ),
                                if (i < employees.length - 1)
                                  const Divider(height: 1),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
