import 'package:intellekt_mobile/core/utils/error_info.dart';
import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/depth.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/constants/colors.dart';
import '../../services/student/test_batch_registration_service.dart';
import 'registration_window.dart';

class TestBatchRegistrationScreen extends StatefulWidget {
  final String rollNo;
  final String? subjectFilter;
  final String? categoryFilter;

  const TestBatchRegistrationScreen({
    super.key,
    required this.rollNo,
    this.subjectFilter,
    this.categoryFilter,
  });

  @override
  State<TestBatchRegistrationScreen> createState() =>
      _TestBatchRegistrationScreenState();
}

class _TestBatchRegistrationScreenState
    extends State<TestBatchRegistrationScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tests = [];
  String? _registeringCode;
  String? _expandedCode;

  @override
  void initState() {
    super.initState();
    _loadTests();
  }

  Future<void> _loadTests() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final tests = await TestBatchRegistrationService.getTests(widget.rollNo);
      if (!mounted) return;
      final sortedTests = List<Map<String, dynamic>>.from(tests);
      sortedTests.sort((a, b) {
        final aRegistered = _isRegistered(a);
        final bRegistered = _isRegistered(b);

        // Tests still requiring registration always appear first.
        if (aRegistered != bRegistered) {
          return aRegistered ? 1 : -1;
        }

        // Keep the nearest relevant date first within each group.
        final aDate = _dateOnly(
          a['writing_date'] ?? a['application_close_date'] ?? a['test_date'],
        );
        final bDate = _dateOnly(
          b['writing_date'] ?? b['application_close_date'] ?? b['test_date'],
        );

        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return aDate.compareTo(bDate);
      });

      setState(() {
        _tests = sortedTests;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = readableError(error);
        _loading = false;
      });
    }
  }

  DateTime? _dateOnly(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  String _formatDate(dynamic value) {
    final date = _dateOnly(value);
    return date == null ? '-' : DateFormat('dd MMM yyyy').format(date);
  }

  bool _isRegistered(Map<String, dynamic> test) =>
      test['is_registered'] == true;

  bool _isCompleted(Map<String, dynamic> test) {
    final status = test['status']?.toString().trim().toLowerCase() ?? '';
    return test['is_completed'] == true ||
        status == 'completed' ||
        status == 'returned';
  }

  bool _isLapsed(Map<String, dynamic> test) =>
      test['is_lapsed'] == true ||
      test['attendance_status']?.toString().trim().toLowerCase() == 'absent';

  String _categoryForTest(Map<String, dynamic> test) {
    if (_isCompleted(test)) return 'Completed';
    if (_isLapsed(test)) return 'Lapsed';
    if (_isRegistered(test)) return 'Registered';
    return 'Yet to Register';
  }

  bool _matchesSubject(Map<String, dynamic> test, String subject) {
    final value = test['subject_name']?.toString().trim().toLowerCase() ?? '';
    if (subject == 'Mathematics') return value.contains('math');
    if (subject == 'Physics') return value.contains('physics');
    return false;
  }

  List<Map<String, dynamic>> get _visibleTests {
    if (widget.subjectFilter == null || widget.categoryFilter == null) {
      return const [];
    }
    return _tests
        .where((test) =>
            _matchesSubject(test, widget.subjectFilter!) &&
            _categoryForTest(test) == widget.categoryFilter)
        .toList();
  }

  List<Map<String, dynamic>> _subjectTests(String subject) =>
      _tests.where((test) => _matchesSubject(test, subject)).toList();

  RegistrationWindow _windowFor(Map<String, dynamic> test) =>
      registrationWindow(
        today: indiaToday(),
        openDate: _dateOnly(test['application_open_date']),
        closeDate: _dateOnly(test['application_close_date']),
        writingCloseDate: _dateOnly(test['writing_close_date']),
      );

  /// A test the student could still sign up for: not registered, not
  /// completed and not lapsed.
  bool _canSignUp(Map<String, dynamic> test) =>
      !_isRegistered(test) && !_isCompleted(test) && !_isLapsed(test);

  Future<void> _startRegistration(Map<String, dynamic> test) async {
    final window = _windowFor(test);
    if (!window.isOpen) {
      _showMessage(window.error!, isError: true);
      return;
    }
    final firstDate = window.firstDate!;
    final lastDate = window.lastDate!;

    var selectedDate = _dateOnly(test['writing_date']);
    if (selectedDate == null ||
        selectedDate.isBefore(firstDate) ||
        selectedDate.isAfter(lastDate)) {
      selectedDate = firstDate;
    }

    final durationValue =
        int.tryParse(test['duration_minutes']?.toString() ?? '');
    if (durationValue != 90 && durationValue != 180) {
      _showMessage(
        'This test has an unsupported slot duration.',
        isError: true,
      );
      return;
    }
    final duration = durationValue!;

    final testCode = test['test_code']?.toString() ?? '';
    if (_registeredTestForDate(selectedDate, testCode) != null) {
      selectedDate = _nextDateWithSlots(firstDate, lastDate, 0, testCode);
      if (selectedDate == null) {
        _showMessage(
          'You have already registered for another test on every available date. Please contact your faculty.',
          isError: true,
        );
        return;
      }
    }

    var slots = _availableSlotsForStudent(selectedDate, duration);
    if (slots.isEmpty) {
      selectedDate = _nextDateWithSlots(firstDate, lastDate, duration, testCode);
      if (selectedDate == null) {
        _showMessage(
          'No valid test slots are available in the registration window.',
          isError: true,
        );
        return;
      }
      slots = _availableSlotsForStudent(selectedDate, duration);
    }

    String? selectedSlot;
    var dateConflict = false;
    DateTime dialogDate = selectedDate;
    List<Map<String, String>> dialogSlots = slots;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  20 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Register for Test',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        test['test_code']?.toString() ?? '-',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Test date',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          FocusManager.instance.primaryFocus?.unfocus();
                          final picked = await showDatePicker(
                            context: context,
                            firstDate: firstDate,
                            lastDate: lastDate,
                            initialDate: dialogDate,
                            helpText: 'Select your test date',
                          );
                          if (picked == null) return;

                          final normalized =
                              DateTime(picked.year, picked.month, picked.day);
                          final alreadyRegisteredCode =
                              _registeredTestForDate(normalized, testCode);
                          final newSlots =
                              _availableSlotsForStudent(normalized, duration);

                          setSheetState(() {
                            dialogDate = normalized;
                            dialogSlots = newSlots;
                            selectedSlot = null;
                            dateConflict = alreadyRegisteredCode != null ||
                                newSlots.isEmpty;
                          });
                        },
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(
                          DateFormat('EEEE, dd MMM yyyy').format(dialogDate),
                        ),
                      ),
                      if (dateConflict) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.error_outline, color: Colors.red.shade700),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'You have already registered for a test in this slot.',
                                  style: TextStyle(
                                    color: Colors.red.shade800,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      const Text(
                        'Available slot',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      ...dialogSlots.map(
                        (slot) => RadioListTile<String>(
                          value: slot['start']! + '|' + slot['end']!,
                          groupValue: selectedSlot,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            slot['label']!,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onChanged: (value) {
                            setSheetState(() {
                              selectedSlot = value;
                            });
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: selectedSlot == null || dateConflict
                              ? null
                              : () async {
                                  final alreadyRegisteredCode =
                                      _registeredTestForDate(dialogDate, testCode);
                                  if (alreadyRegisteredCode != null) {
                                    setSheetState(() {
                                      dateConflict = true;
                                      selectedSlot = null;
                                    });
                                    await _showAlreadyRegisteredDialog(
                                      alreadyRegisteredCode,
                                    );
                                    return;
                                  }
                                  final parts = selectedSlot!.split('|');
                                  Navigator.of(sheetContext).pop();
                                  await _register(
                                    test,
                                    DateFormat('yyyy-MM-dd').format(dialogDate),
                                    parts[0],
                                    parts[1],
                                  );
                                },
                          child: const Text('Confirm Registration'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  int? _timeToMinutes(dynamic value) {
    if (value == null) return null;
    final parts = value.toString().trim().split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1].substring(0, 2));
    if (hour == null || minute == null) return null;
    return hour * 60 + minute;
  }

  bool _intervalsOverlap(int startA, int endA, int startB, int endB) =>
      startA < endB && endA > startB;

  List<Map<String, String>> _availableSlotsForStudent(
    DateTime date,
    int duration,
  ) {
    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    final bookedIntervals = _tests
        .where((test) {
          final registeredDate = _dateOnly(test['registered_writing_date']);
          final start = test['registered_slot_start'];
          final end = test['registered_slot_end'];
          return registeredDate != null &&
              DateFormat('yyyy-MM-dd').format(registeredDate) == dateKey &&
              start != null &&
              end != null;
        })
        .map((test) => (
              _timeToMinutes(test['registered_slot_start']),
              _timeToMinutes(test['registered_slot_end']),
            ))
        .where((interval) => interval.$1 != null && interval.$2 != null)
        .toList();

    return _slotsForDate(date, duration).where((slot) {
      final candidateStart = _timeToMinutes(slot['start']);
      final candidateEnd = _timeToMinutes(slot['end']);
      if (candidateStart == null || candidateEnd == null) return false;

      return !bookedIntervals.any((booked) => _intervalsOverlap(
            candidateStart,
            candidateEnd,
            booked.$1!,
            booked.$2!,
          ));
    }).toList();
  }

  String? _registeredTestForDate(DateTime date, String currentTestCode) {
    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    for (final test in _tests) {
      if (!_isRegistered(test)) continue;
      final registeredDuration =
          int.tryParse(test['duration_minutes']?.toString() ?? '');
      // Allow two 90-minute tests on one date. A registered 180-minute test
      // blocks any additional test registration for that date.
      if (registeredDuration != 180) continue;
      final registeredCode = test['test_code']?.toString().trim() ?? '';
      if (registeredCode.isEmpty ||
          registeredCode.toUpperCase() == currentTestCode.trim().toUpperCase()) {
        continue;
      }
      final registeredDate = _dateOnly(test['registered_writing_date']);
      if (registeredDate != null &&
          DateFormat('yyyy-MM-dd').format(registeredDate) == dateKey) {
        return registeredCode;
      }
    }
    return null;
  }

  Future<void> _showAlreadyRegisteredDialog(String testCode) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Already registered on this day'),
        content: Text(
          '$testCode has been registered on this day already. Please pick a different date.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  DateTime? _nextDateWithSlots(
    DateTime firstDate,
    DateTime lastDate,
    int duration,
    String currentTestCode,
  ) {
    var date = firstDate;
    while (!date.isAfter(lastDate)) {
      if (_registeredTestForDate(date, currentTestCode) == null &&
          _availableSlotsForStudent(date, duration == 0 ? 90 : duration).isNotEmpty) {
        return date;
      }
      date = date.add(const Duration(days: 1));
    }
    return null;
  }

  List<Map<String, String>> _slotsForDate(DateTime date, int duration) {
    final isSunday = date.weekday == DateTime.sunday;

    if (duration == 90) {
      if (isSunday) {
        return [
          {'start': '07:00', 'end': '08:30', 'label': '7:00 AM - 8:30 AM'},
          {'start': '08:30', 'end': '10:00', 'label': '8:30 AM - 10:00 AM'},
          {'start': '10:00', 'end': '11:30', 'label': '10:00 AM - 11:30 AM'},
          {'start': '11:30', 'end': '13:00', 'label': '11:30 AM - 1:00 PM'},
        ];
      }

      return [
        {'start': '17:30', 'end': '19:00', 'label': '5:30 PM - 7:00 PM'},
        {'start': '19:00', 'end': '20:30', 'label': '7:00 PM - 8:30 PM'},
      ];
    }

    if (duration == 180) {
      if (isSunday) {
        return [
          {'start': '07:00', 'end': '10:00', 'label': '7:00 AM - 10:00 AM'},
          {'start': '10:00', 'end': '13:00', 'label': '10:00 AM - 1:00 PM'},
        ];
      }

      return [
        {'start': '17:30', 'end': '20:30', 'label': '5:30 PM - 8:30 PM'},
      ];
    }

    return [];
  }

  Future<void> _register(
    Map<String, dynamic> test,
    String writingDate,
    String slotStart,
    String slotEnd,
  ) async {
    final testCode = test['test_code']?.toString() ?? '';
    if (testCode.isEmpty) return;

    setState(() => _registeringCode = testCode);

    try {
      await TestBatchRegistrationService.register(
        rollNo: widget.rollNo,
        testCode: testCode,
        writingDate: writingDate,
        slotStart: slotStart,
        slotEnd: slotEnd,
      );

      if (!mounted) return;
      _showMessage('Test registration completed successfully.');
      await _loadTests();
    } catch (error) {
      if (!mounted) return;
      final info = ErrorInfo.from(error);
      final conflictMatch = RegExp(
        r'^([A-Z0-9]+) has been registered on this day already',
        caseSensitive: false,
      ).firstMatch(info.raw);
      if (conflictMatch != null) {
        await _showAlreadyRegisteredDialog(conflictMatch.group(1)!);
      } else {
        _showMessage(info.text, isError: true);
      }
    } finally {
      if (mounted) setState(() => _registeringCode = null);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isError ? ErrorInfo.parse(message).text : message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.red.shade700 : AppColors.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subject = widget.subjectFilter;
    final category = widget.categoryFilter;
    final visibleTests = _visibleTests;

    final title = subject == null
        ? 'Test Registration'
        : category == null
            ? subject + ' Registration'
            : category;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(title),
      ),
      body: PageReveal(child: RefreshIndicator(
        onRefresh: _loadTests,
        child: _loading
            ? ListView(children: const [
                SizedBox(height: 260),
                Center(child: AppLoader()),
              ])
            : _error != null
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 150),
                      ErrorNotice(_error!, onRetry: _loadTests),
                    ],
                  )
                : subject == null
                    ? _subjectSelection()
                    : category == null
                        ? _categorySelection(subject)
                        : visibleTests.isEmpty
                            ? ListView(
                                padding: const EdgeInsets.all(24),
                                children: const [
                                  SizedBox(height: 100),
                                  AnimatedEmptyState(
                                    icon: Icons.event_busy_rounded,
                                    title: 'Nothing here yet',
                                    message: 'No tests in this section.',
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: visibleTests.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 12),
                                itemBuilder: (context, index) => index < 6 ? FadeSlideIn(index: index, child: _testCard(visibleTests[index])) : _testCard(visibleTests[index]),
                              ),
      )),
    );
  }

  Widget _subjectSelection() {
    // The backend already filters posted tests using the student's registered
    // subject(s). Build the subject selector from those eligible tests so an
    // unregistered subject is disabled/hidden instead of being shown.
    final mathematicsAvailable = _subjectTests('Mathematics').isNotEmpty;
    final physicsAvailable = _subjectTests('Physics').isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 10),
        const Text(
          'Select Subject',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 14),
        if (mathematicsAvailable)
          _subjectCard(
            subject: 'Mathematics',
            icon: Icons.calculate_outlined,
          ),
        if (mathematicsAvailable && physicsAvailable)
          const SizedBox(height: 14),
        if (physicsAvailable)
          _subjectCard(
            subject: 'Physics',
            icon: Icons.science_outlined,
          ),
        if (!mathematicsAvailable && !physicsAvailable)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: Text(
              'No tests are currently available for your registered subject(s).',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF6B7280),
                fontSize: 16,
              ),
            ),
          ),
      ],
    );
  }

  Widget _subjectCard({required String subject, required IconData icon}) {
    return TiltCard(
      child: RevealCard(
      elevation: 2,
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TestBatchRegistrationScreen(rollNo: widget.rollNo, subjectFilter: subject))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: Row(children: [
            Container(width: 52, height: 52, decoration: BoxDecoration(gradient: const LinearGradient(colors: [AppTones.royal, AppTones.navy], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: AppTones.royal.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 6))]), child: Icon(icon, color: Colors.white, size: 28)),
            const SizedBox(width: 16),
            Expanded(child: Text(subject, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.primary))),
            const Icon(Icons.chevron_right_rounded, color: AppColors.primary, size: 30),
          ]),
        ),
      ),
    ));
  }

  Widget _categorySelection(String subject) {
    final tests = _subjectTests(subject);
    final yetToRegister = tests.where((test) => _categoryForTest(test) == 'Yet to Register').length;
    final registered = tests.where((test) => _categoryForTest(test) == 'Registered').length;
    final completed = tests.where((test) => _categoryForTest(test) == 'Completed').length;
    final lapsed = tests.where((test) => _categoryForTest(test) == 'Lapsed').length;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 10),
        const SizedBox(height: 16),
        _categoryCard(title: 'Yet to Register', subtitle: yetToRegister.toString() + (yetToRegister == 1 ? ' test' : ' tests'), icon: Icons.app_registration_outlined, category: 'Yet to Register'),
        const SizedBox(height: 12),
        _categoryCard(title: 'Registered', subtitle: registered.toString() + (registered == 1 ? ' test' : ' tests'), icon: Icons.event_available_outlined, category: 'Registered'),
        const SizedBox(height: 12),
        _categoryCard(title: 'Completed', subtitle: completed.toString() + (completed == 1 ? ' test' : ' tests'), icon: Icons.task_alt_outlined, category: 'Completed'),
        const SizedBox(height: 12),
        _categoryCard(title: 'Lapsed', subtitle: lapsed.toString() + (lapsed == 1 ? ' test' : ' tests'), icon: Icons.event_busy_outlined, category: 'Lapsed'),
      ],
    );
  }

  Widget _categoryCard({required String title, required String subtitle, required IconData icon, required String category}) {
    return TiltCard(
      child: RevealCard(
      elevation: 2,
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TestBatchRegistrationScreen(
                rollNo: widget.rollNo,
                subjectFilter: widget.subjectFilter,
                categoryFilter: category,
              ),
            ),
          );
          if (mounted) await _loadTests();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          child: Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(gradient: const LinearGradient(colors: [AppTones.royal, AppTones.navy], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: AppTones.royal.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 6))]), child: Icon(icon, color: Colors.white)),
            const SizedBox(width: 15),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primary)),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(color: Color(0xFF6B7280))),
            ])),
            const Icon(Icons.chevron_right_rounded, color: AppColors.primary, size: 30),
          ]),
        ),
      ),
    ));
  }

  Widget _testCard(Map<String, dynamic> test) {
    final registered = _isRegistered(test);
    final code = test['test_code']?.toString() ?? '-';
    final subject = test['subject_name']?.toString() ?? '-';
    final isExpanded = _expandedCode == code;
    final canSignUp = _canSignUp(test);
    final window = canSignUp ? _windowFor(test) : null;

    final marks = test['total_marks']?.toString() ?? '-';
    final duration = test['duration_minutes']?.toString() ?? '-';
    final portion = test['portion']?.toString() ?? '';
    final chapter = test['chapter']?.toString() ?? '';

    final details = <String>[
      'Marks: $marks',
      'Duration: $duration minutes',
      if (portion.isNotEmpty) 'Portion: $portion',
      if (chapter.isNotEmpty) 'Chapter: $chapter',
      'Registration: ${_formatDate(test['application_open_date'])} - ${_formatDate(test['application_close_date'])}',
    ];

    if (registered) {
      details.add(
        'Registered writing date: ${_formatDate(test['registered_writing_date'])}',
      );
      final slotStart = test['registered_slot_start']?.toString();
      final slotEnd = test['registered_slot_end']?.toString();
      if (slotStart != null &&
          slotEnd != null &&
          slotStart.isNotEmpty &&
          slotEnd.isNotEmpty) {
        details.add('Registered slot: ${_slotLabel(slotStart, slotEnd)}');
      }
    }

    return RevealCard(
      elevation: isExpanded ? 3 : 2,
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _expandedCode = isExpanded ? null : code;
              });
            },
            borderRadius: BorderRadius.circular(12),
            splashColor: AppColors.primary.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$subject  •  $code',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  _statusChip(
                    _isCompleted(test)
                        ? 'Completed'
                        : _isLapsed(test)
                            ? 'Lapsed'
                            : registered
                                ? 'Registered'
                                : window != null && window.isOpen
                                    ? 'Available'
                                    : 'Not open',
                    _isLapsed(test) || _isCompleted(test) || registered,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ),
          if (window != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: window.isOpen
                  ? SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                        ),
                        onPressed: _registeringCode == code
                            ? null
                            : () => _startRegistration(test),
                        icon: _registeringCode == code
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: AppLoader(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.app_registration_outlined,
                              ),
                        label: Text(
                          _registeringCode == code
                              ? 'Registering...'
                              : 'Register for Test',
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          window.error!,
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ErrorInfo.parse(window.error!).solution,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
            ),
          if (isExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...details.map(
                    (detail) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        detail,
                        style: const TextStyle(
                          color: Color(0xFF4B5563),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusChip(String label, bool registered) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: registered
            ? Colors.green.withValues(alpha: 0.12)
            : AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: registered ? Colors.green.shade700 : AppColors.primary,
        ),
      ),
    );
  }

  String _slotLabel(String start, String end) {
    String format(String value) {
      final parts = value.split(':');
      if (parts.length < 2) return value;
      final hour = int.tryParse(parts[0]) ?? 0;
      final minute = parts[1].substring(0, 2);
      final suffix = hour >= 12 ? 'PM' : 'AM';
      final hour12 = hour % 12 == 0 ? 12 : hour % 12;
      return '$hour12:$minute $suffix';
    }

    return '${format(start)} - ${format(end)}';
  }
}
