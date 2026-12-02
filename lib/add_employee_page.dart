
import 'package:flutter/material.dart';
import 'attendance_report_calculator.dart';
import 'employee_storage.dart';
import 'shift_holiday_storage.dart';

class AddEmployeePage extends StatefulWidget {
  const AddEmployeePage({super.key});

  @override
  State<AddEmployeePage> createState() =>
      _AddEmployeePageState();
}

class _AddEmployeePageState extends State<AddEmployeePage> {
  final nameController = TextEditingController();
  final idController = TextEditingController();
  final passwordController = TextEditingController();
  final designationController = TextEditingController();

  bool isSaving = false;
  bool showPassword = false;
  List<ShiftSchedule> availableShifts = [];
  String? selectedShiftId;

  @override
  void initState() {
    super.initState();
    _loadShifts();
  }

  Future<void> _loadShifts() async {
    final loaded = await ShiftHolidayStorage.getShifts();
    if (!mounted) return;
    setState(() {
      availableShifts = loaded;
    });
  }

  static const Color navy = Color(0xFF102B5C);
  static const Color blue = Color(0xFF2867D8);
  static const Color background = Color(0xFFF3F7FD);
  static const Color muted = Color(0xFF64748B);

  @override
  void dispose() {
    nameController.dispose();
    idController.dispose();
    passwordController.dispose();
    designationController.dispose();
    super.dispose();
  }

  void showMessage(String message, {bool success = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
        success ? const Color(0xFF138A63) : null,
      ),
    );
  }

  Future<void> saveEmployee() async {
    if (isSaving) return;

    final name = nameController.text.trim();
    final id = idController.text.trim().toUpperCase();
    final password = passwordController.text.trim();
    final designation = designationController.text.trim();

    if (name.isEmpty || id.isEmpty || password.isEmpty) {
      showMessage('Please fill all fields');
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      String? selectedShiftName;
      for (final shift in availableShifts) {
        if (shift.id == selectedShiftId) {
          selectedShiftName = shift.name;
          break;
        }
      }
      final added = await EmployeeStorage.addEmployee(
        employeeId: id,
        employeeName: name,
        password: password,
        designation: designation,
        shiftId: selectedShiftId,
        shiftName: selectedShiftName,
      );

      if (!mounted) return;

      if (added) {
        nameController.clear();
        idController.clear();
        passwordController.clear();
        designationController.clear();
        setState(() {
          selectedShiftId = null;
        });

        showMessage(
          'Employee Added Successfully!',
          success: true,
        );
      } else {
        showMessage('Employee ID Already Exists!');
      }
    } catch (e) {
      if (!mounted) return;
      final errorStr = e.toString();
      final String userMsg;
      if (errorStr.contains('client is offline') || errorStr.contains('unavailable')) {
        userMsg = 'Firebase connection issue: Unable to reach the server. Please check internet connectivity and try again.';
      } else if (errorStr.contains('permission-denied')) {
        userMsg = 'Permission denied: Administrator privileges required to add employees.';
      } else if (errorStr.contains('email-already-in-use')) {
        userMsg = 'This Employee ID is already registered in Firebase Authentication.';
      } else if (errorStr.contains('weak-password')) {
        userMsg = 'Password is too weak. Please use at least 6 characters.';
      } else {
        userMsg = 'Error saving employee: $e';
      }
      showMessage(userMsg);
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  Widget buildInput({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    bool passwordField = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: navy,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 9),
        TextField(
          controller: controller,
          obscureText: passwordField && !showPassword,
          textCapitalization: label == 'Employee ID'
              ? TextCapitalization.characters
              : TextCapitalization.none,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              color: Color(0xFF94A3B8),
            ),
            prefixIcon: Icon(
              icon,
              color: blue,
            ),
            suffixIcon: passwordField
                ? IconButton(
              tooltip: showPassword
                  ? 'Hide password'
                  : 'Show password',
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
            )
                : null,
            filled: true,
            fillColor: const Color(0xFFF8FAFD),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFFDCE5F0),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFFDCE5F0),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: blue,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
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
          'Add Employee',
          style: TextStyle(
            color: navy,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(
          color: navy,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 650,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),

                // PAGE HEADING
                const Text(
                  'Employee Registration',
                  style: TextStyle(
                    color: navy,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  'Add a new employee to the attendance system.',
                  style: TextStyle(
                    color: muted,
                    fontSize: 14,
                  ),
                ),

                const SizedBox(height: 26),

                // MAIN FORM CARD
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFE3EAF4),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: navy.withOpacity(0.05),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.start,
                    children: [
                      // HEADER ICON
                      Row(
                        children: [
                          Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE9F1FF),
                              borderRadius:
                              BorderRadius.circular(15),
                            ),
                            child: const Icon(
                              Icons.person_add_alt_1_rounded,
                              color: blue,
                              size: 30,
                            ),
                          ),

                          const SizedBox(width: 16),

                          const Expanded(
                            child: Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Register New Employee',
                                  style: TextStyle(
                                    color: navy,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Text(
                                  'Enter employee details below',
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 28),
                      const Divider(),
                      const SizedBox(height: 25),

                      // EMPLOYEE NAME
                      buildInput(
                        label: 'Employee Name',
                        hint: 'Enter full name',
                        icon: Icons.person_outline_rounded,
                        controller: nameController,
                      ),

                      const SizedBox(height: 22),

                      // EMPLOYEE ID
                      buildInput(
                        label: 'Employee ID',
                        hint: 'Example: EMP002',
                        icon: Icons.badge_outlined,
                        controller: idController,
                      ),

                      const SizedBox(height: 22),

                      // PASSWORD
                      buildInput(
                        label: 'Password',
                        hint: 'Create employee password',
                        icon: Icons.lock_outline_rounded,
                        controller: passwordController,
                        passwordField: true,
                      ),

                      const SizedBox(height: 22),

                      buildInput(
                        label: 'Designation',
                        hint: 'Example: Manager',
                        icon: Icons.work_outline_rounded,
                        controller: designationController,
                      ),

                      if (availableShifts.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        const Text(
                          'Work Shift',
                          style: TextStyle(
                            color: navy,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 9),
                        DropdownButtonFormField<String?>(
                          initialValue: selectedShiftId,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(
                              Icons.schedule_rounded,
                              color: blue,
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFD),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFFDCE5F0),
                              ),
                            ),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Use Default Shift'),
                            ),
                            for (final shift in availableShifts)
                              DropdownMenuItem<String?>(
                                value: shift.id,
                                child: Text(
                                  '${shift.name} (${shift.startTime} - ${shift.endTime})',
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              selectedShiftId = value;
                            });
                          },
                        ),
                      ],

                      const SizedBox(height: 14),

                      const Row(
                        crossAxisAlignment:
                        CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: muted,
                            size: 17,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Employees can use their ID and password to sign in.',
                              style: TextStyle(
                                color: muted,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 30),

                      // SAVE BUTTON
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton.icon(
                          onPressed:
                          isSaving ? null : saveEmployee,
                          icon: isSaving
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child:
                            CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                              : const Icon(
                            Icons.save_rounded,
                          ),
                          label: Text(
                            isSaving
                                ? 'Saving Employee...'
                                : 'Save Employee',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: blue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                              BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                const Center(
                  child: Text(
                    'Attendance Management System',
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 12,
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
}
