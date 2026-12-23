import 'package:intellekt_mobile/core/ui/motion.dart';
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/colors.dart';
import '../../../providers/student/attendance_provider.dart';
import '../../../services/student/student_service.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  String _rollNo = '';
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  Set<int> _enrolledSubjectIds = <int>{};
  int? _selectedSubjectId;
  bool _subjectsLoading = true;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((result) => result != ConnectivityResult.none) && _rollNo.isNotEmpty) {
        context.read<AttendanceProvider>().loadAttendance(_rollNo).then((_) {
          if (mounted) _loadEnrolledSubjects();
        });
      }
    });
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final roll = GoRouterState.of(context).uri.queryParameters['roll'] ?? 'IA001';
    if (_rollNo != roll) {
      _rollNo = roll;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<AttendanceProvider>().loadAttendance(_rollNo).then((_) {
          if (mounted) _loadEnrolledSubjects();
        });
      });
    }
  }

  Future<void> _loadEnrolledSubjects() async {
    setState(() => _subjectsLoading = true);
    try {
      final student = await StudentService.getStudent(_rollNo);
      final rawIds = student['subject_ids'];
      var ids = rawIds is List
          ? rawIds.map((value) => int.tryParse(value.toString())).whereType<int>().toSet()
          : <int>{};

      // Some older student records may have attendance but no
      // student_subjects mapping. In that case, use the subjects
      // represented by the student's actual attendance records.
      if (ids.isEmpty) {
        final attendance = context.read<AttendanceProvider>().attendance;
        ids = attendance
            .map((item) => int.tryParse(item['subject_id']?.toString() ?? ''))
            .whereType<int>()
            .where((id) => id == 1 || id == 2)
            .toSet();
      }
      if (!mounted) return;
      setState(() {
        _enrolledSubjectIds = ids;
        if (_selectedSubjectId != null && !ids.contains(_selectedSubjectId)) {
          _selectedSubjectId = null;
        }
      });
    } catch (_) {
      if (!mounted) return;
      // Compatibility fallback for older API deployments.
      final attendance = context.read<AttendanceProvider>().attendance;
      final ids = attendance
          .map((item) => int.tryParse(item['subject_id']?.toString() ?? ''))
          .whereType<int>()
          .where((id) => id == 1 || id == 2)
          .toSet();
      setState(() {
        _enrolledSubjectIds = ids;
        if (_selectedSubjectId != null && !ids.contains(_selectedSubjectId)) {
          _selectedSubjectId = null;
        }
      });
    } finally {
      if (mounted) setState(() => _subjectsLoading = false);
    }
  }

  String _subjectName(int id) => id == 1 ? 'Mathematics' : 'Physics';

  List<Map<String, dynamic>> _subjectAttendance(
    List<Map<String, dynamic>> all,
    int subjectId,
  ) {
    final records = all.where((item) {
      return int.tryParse(item['subject_id']?.toString() ?? '') == subjectId;
    }).toList();
    records.sort((a, b) {
      final aDate = DateTime.tryParse(a['attendance_date']?.toString() ?? '') ?? DateTime(1970);
      final bDate = DateTime.tryParse(b['attendance_date']?.toString() ?? '') ?? DateTime(1970);
      return bDate.compareTo(aDate);
    });
    return records;
  }

  List<int> get _availableYears {
    final currentYear = DateTime.now().year;
    return [currentYear - 1, currentYear, currentYear + 1];
  }

  void _selectYear(int? year) {
    if (year == null) return;
    final now = DateTime.now();
    final month = year == now.year && _selectedMonth.month > now.month
        ? now.month
        : _selectedMonth.month;
    setState(() => _selectedMonth = DateTime(year, month));
  }

  void _selectMonthNumber(int? month) {
    if (month == null) return;
    final now = DateTime.now();
    if (_selectedMonth.year == now.year && month > now.month) return;
    setState(() => _selectedMonth = DateTime(_selectedMonth.year, month));
  }

  Widget _attendanceFilter<T>({
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.grey.shade400),
              borderRadius: BorderRadius.circular(9),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                isDense: true,
                iconSize: 18,
                style: const TextStyle(fontSize: 13, color: Color(0xFF1F2937)),
                items: items,
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AttendanceProvider>();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: const Color(0xFF000153),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('INTELLEKT', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: PageReveal(child: SafeArea(child: _buildBody(provider))),
    );
  }

  Widget _buildBody(AttendanceProvider provider) {
    if (provider.isLoading || _subjectsLoading) {
      return const SkeletonList(count: 4);
    }
    if (provider.error != null) {
      return Center(
        child: AnimatedEmptyState(
          icon: Icons.wifi_off_rounded,
          title: 'Unable to load attendance',
          message: 'Please check your internet connection and try again.',
          action: FilledButton.icon(
            onPressed: () async {
              await context.read<AttendanceProvider>().loadAttendance(_rollNo);
              if (mounted) await _loadEnrolledSubjects();
            },
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ),
      );
    }

    final subjectIds = _enrolledSubjectIds.where((id) => id == 1 || id == 2).toList()..sort();
    final visibleRecords = provider.attendance.where((item) {
      final id = int.tryParse(item['subject_id']?.toString() ?? '');
      final date = DateTime.tryParse(item['attendance_date']?.toString() ?? '');
      return id != null &&
          date != null &&
          date.year == _selectedMonth.year &&
          subjectIds.contains(id) &&
          (_selectedSubjectId == null || id == _selectedSubjectId);
    }).toList();
    final present = visibleRecords.where((item) => item['status']?.toString().toLowerCase() == 'present').length;
    final absent = visibleRecords.where((item) => item['status']?.toString().toLowerCase() == 'absent').length;
    final sorted = List<Map<String, dynamic>>.from(visibleRecords)
      ..sort((a, b) => (DateTime.tryParse(b['attendance_date']?.toString() ?? '') ?? DateTime(1970))
          .compareTo(DateTime.tryParse(a['attendance_date']?.toString() ?? '') ?? DateTime(1970)));

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FadeSlideIn(child: SectionTitle('Attendance')),
          const SizedBox(height: 25),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _attendanceFilter<int>(
                label: 'Year',
                value: _selectedMonth.year,
                items: _availableYears.map((year) => DropdownMenuItem<int>(
                  value: year,
                  child: Text('$year', overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: _selectYear,
              ),
              const SizedBox(width: 8),
              _attendanceFilter<int>(
                label: 'Month',
                value: _selectedMonth.month,
                items: List.generate(12, (index) => index + 1)
                    .where((month) => _selectedMonth.year != DateTime.now().year ||
                        month <= DateTime.now().month)
                    .map((month) => DropdownMenuItem<int>(
                      value: month,
                      child: Text(DateFormat('MMM').format(DateTime(2000, month)),
                          overflow: TextOverflow.ellipsis),
                    )).toList(),
                onChanged: _selectMonthNumber,
              ),
              if (subjectIds.isNotEmpty) ...[
                const SizedBox(width: 8),
                _attendanceFilter<int>(
                  label: 'Subject',
                  value: _selectedSubjectId ?? 0,
                  items: [
                    const DropdownMenuItem<int>(
                      value: 0,
                      child: Text('All Subjects', overflow: TextOverflow.ellipsis),
                    ),
                    ...subjectIds.map((id) => DropdownMenuItem<int>(
                      value: id,
                      child: Text(_subjectName(id), overflow: TextOverflow.ellipsis),
                    )),
                  ],
                  onChanged: (id) {
                    setState(() => _selectedSubjectId = id == null || id == 0 ? null : id);
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 22),
          if (_selectedSubjectId == null) ...[
            FadeSlideIn(index: 2, child: _AttendanceSummaryCard(
              title: 'Overall Attendance',
              present: present,
              absent: absent,
              lastUpdatedDate: sorted.isEmpty
                  ? 'No Data'
                  : DateFormat('dd-MM-yyyy').format(DateTime.parse(sorted.first['attendance_date'].toString())),
            )),
            const SizedBox(height: 24),
          ],
          if (subjectIds.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No enrolled subjects found.', style: TextStyle(color: Colors.grey)),
              ),
            )
          else ...[
            for (final subjectId in (_selectedSubjectId == null
                ? subjectIds
                : subjectIds.where((id) => id == _selectedSubjectId))) ...[
              FadeSlideIn(index: 3, child: _SubjectAttendanceSection(
                title: _subjectName(subjectId),
                attendance: _subjectAttendance(provider.attendance, subjectId),
                month: _selectedMonth,
                onSwipeMonth: (direction) {
                  setState(() {
                    _selectedMonth = DateTime(
                      _selectedMonth.year,
                      _selectedMonth.month + direction,
                    );
                  });
                },
              )),
              const SizedBox(height: 24),
            ],
          ],
        ],
      ),
    );
  }
}

class _SubjectAttendanceSection extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> attendance;
  final DateTime month;
  final ValueChanged<int> onSwipeMonth;

  const _SubjectAttendanceSection({
    required this.title,
    required this.attendance,
    required this.month,
    required this.onSwipeMonth,
  });

  @override
  Widget build(BuildContext context) {
    final monthRecords = attendance.where((item) {
      final date = DateTime.tryParse(item['attendance_date']?.toString() ?? '');
      return date != null && date.year == month.year && date.month == month.month;
    }).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppColors.primary, fontSize: 23, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          GestureDetector(
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity.abs() < 100) return;
              onSwipeMonth(velocity < 0 ? 1 : -1);
            },
            child: AnimatedSwitcher(
              duration: AppMotion.medium,
              switchInCurve: AppMotion.emphasized,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.08, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: _SubjectCalendar(
                key: ValueKey('${month.year}-${month.month}'),
                month: month,
                attendance: monthRecords,
              ),
            ),
          ),

        ],
      ),
    );
  }
}

class _SubjectCalendar extends StatelessWidget {
  final DateTime month;
  final List<Map<String, dynamic>> attendance;

  const _SubjectCalendar({super.key, required this.month, required this.attendance});

  @override
  Widget build(BuildContext context) {
    final firstWeekday = DateTime(month.year, month.month, 1).weekday;
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final statusByDay = <int, String>{};
    for (final item in attendance) {
      final date = DateTime.tryParse(item['attendance_date']?.toString() ?? '');
      if (date != null) statusByDay[date.day] = item['status']?.toString().trim().toLowerCase() ?? '';
    }
    final cellCount = ((firstWeekday - 1 + daysInMonth + 6) ~/ 7) * 7;
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Column(
      children: [
        Center(
          child: Text(
            DateFormat('MMMM yyyy').format(month),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF1F2937)),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: weekdays.map((day) => Expanded(
            child: Center(child: Text(day, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.grey))),
          )).toList(),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cellCount,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 7,
            crossAxisSpacing: 5,
            childAspectRatio: 1.15,
          ),
          itemBuilder: (context, index) {
            final day = index - firstWeekday + 2;
            if (day < 1 || day > daysInMonth) return const SizedBox.shrink();
            final status = statusByDay[day];
            final isPresent = status == 'present';
            final isAbsent = status == 'absent';
            final color = isPresent ? Colors.green : isAbsent ? Colors.red : Colors.transparent;
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.6, end: 1),
              duration: Duration(milliseconds: 260 + index * 12),
              curve: Curves.easeOutBack,
              builder: (context, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: status == null ? 0 : 0.14),
                border: Border.all(color: color.withValues(alpha: status == null ? 0.12 : 0.65)),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                '$day',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: status == null ? FontWeight.w500 : FontWeight.w800,
                  color: isPresent ? Colors.green.shade800 : isAbsent ? Colors.red.shade800 : const Color(0xFF374151),
                ),
              ),
            ),
            );
          },
        ),
        const SizedBox(height: 14),
        const Wrap(
          alignment: WrapAlignment.center,
          spacing: 20,
          runSpacing: 8,
          children: [
            _CalendarLegend(color: Colors.green, label: 'Present'),
            _CalendarLegend(color: Colors.red, label: 'Absent'),
          ],
        ),
      ],
    );
  }
}

class _CalendarLegend extends StatelessWidget {
  final Color color;
  final String label;
  const _CalendarLegend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
      ],
    );
  }
}

class _AttendanceSummaryCard extends StatelessWidget {
  final String title;
  final int present;
  final int absent;
  final String lastUpdatedDate;

  const _AttendanceSummaryCard({
    required this.title,
    required this.present,
    required this.absent,
    required this.lastUpdatedDate,
  });

  @override
  Widget build(BuildContext context) {
    final total = present + absent;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppColors.primary, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SummaryText(label: 'Present', value: present, color: Colors.green),
                    const SizedBox(height: 16),
                    _SummaryText(label: 'Absent', value: absent, color: Colors.red),
                  ],
                ),
              ),
              total == 0
                  ? const SizedBox(
                      width: 120,
                      height: 120,
                      child: Center(child: Text('No Data')),
                    )
                  : ProgressRing(
                      value: present / total,
                      size: 120,
                      stroke: 12,
                      color: AppColors.success,
                      label: 'present',
                    ),
            ],
          ),
          const SizedBox(height: 18),
          Text('Last Attendance Updated Date: $lastUpdatedDate', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 13)),
        ],
      ),
    );
  }
}

class _SummaryText extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _SummaryText({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text('$label  ', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
          CountUp(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary)),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: AppTones.haze, width: 1.2),
    boxShadow: AppTones.depth(),
  );
}
