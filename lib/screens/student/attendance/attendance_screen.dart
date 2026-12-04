import 'package:fl_chart/fl_chart.dart';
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
        if (!ids.contains(_selectedSubjectId)) {
          _selectedSubjectId = ids.isEmpty ? null : (ids.contains(1) ? 1 : ids.first);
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
        if (!ids.contains(_selectedSubjectId)) {
          _selectedSubjectId = ids.isEmpty ? null : (ids.contains(1) ? 1 : ids.first);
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

  void _changeMonth(int offset) {
    final nextMonth = DateTime(_selectedMonth.year, _selectedMonth.month + offset);
    final earliestMonth = DateTime(2020, 1);
    final currentMonth = DateTime.now();
    if (nextMonth.isBefore(earliestMonth) ||
        nextMonth.isAfter(DateTime(currentMonth.year, currentMonth.month))) {
      return;
    }
    setState(() => _selectedMonth = nextMonth);
  }

  Future<void> _selectMonth() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'Select Month',
    );
    if (selected != null) {
      setState(() => _selectedMonth = DateTime(selected.year, selected.month));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AttendanceProvider>();
    return Scaffold(
      backgroundColor: const Color(0xFFECECEF),
      appBar: AppBar(
        backgroundColor: const Color(0xFF000153),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('INTELLEKT', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(child: _buildBody(provider)),
    );
  }

  Widget _buildBody(AttendanceProvider provider) {
    if (provider.isLoading || _subjectsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(provider.error!, textAlign: TextAlign.center),
        ),
      );
    }

    final subjectIds = _enrolledSubjectIds.where((id) => id == 1 || id == 2).toList()..sort();
    final visibleRecords = provider.attendance.where((item) {
      final id = int.tryParse(item['subject_id']?.toString() ?? '');
      return id != null && subjectIds.contains(id);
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
          const Text(
            'Attendance',
            style: TextStyle(color: Color(0xFF000153), fontSize: 30, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 25),
          Row(
            children: [
              const Text('Month', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Previous month',
                onPressed: _selectedMonth.isAfter(DateTime(2020, 1))
                    ? () => _changeMonth(-1)
                    : null,
                icon: const Icon(Icons.chevron_left),
                visualDensity: VisualDensity.compact,
              ),
              InkWell(
                onTap: _selectMonth,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.grey.shade400),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Text(DateFormat('MM/yyyy').format(_selectedMonth)),
                      const SizedBox(width: 10),
                      const Icon(Icons.calendar_month_outlined, size: 20),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: _selectedMonth.year == DateTime.now().year &&
                        _selectedMonth.month == DateTime.now().month
                    ? null
                    : () => _changeMonth(1),
                icon: const Icon(Icons.chevron_right),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 22),
          _AttendanceSummaryCard(
            present: present,
            absent: absent,
            lastUpdatedDate: sorted.isEmpty
                ? 'No Data'
                : DateFormat('dd-MM-yyyy').format(DateTime.parse(sorted.first['attendance_date'].toString())),
          ),
          const SizedBox(height: 24),
          if (subjectIds.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No enrolled subjects found.', style: TextStyle(color: Colors.grey)),
              ),
            )
          else ...[
            if (subjectIds.length > 1) ...[
              const Text(
                'Subject',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey.shade400),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: subjectIds.contains(_selectedSubjectId)
                        ? _selectedSubjectId
                        : subjectIds.first,
                    isExpanded: true,
                    hint: const Text('Select Subject'),
                    items: subjectIds.map((id) {
                      return DropdownMenuItem<int>(
                        value: id,
                        child: Text(_subjectName(id)),
                      );
                    }).toList(),
                    onChanged: (id) {
                      if (id != null) setState(() => _selectedSubjectId = id);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 18),
            ],
            _SubjectAttendanceSection(
              title: _subjectName(
                subjectIds.contains(_selectedSubjectId)
                    ? _selectedSubjectId!
                    : subjectIds.first,
              ),
              attendance: _subjectAttendance(
                provider.attendance,
                subjectIds.contains(_selectedSubjectId)
                    ? _selectedSubjectId!
                    : subjectIds.first,
              ),
              month: _selectedMonth,
            ),
            const SizedBox(height: 24),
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

  const _SubjectAttendanceSection({
    required this.title,
    required this.attendance,
    required this.month,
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
          _SubjectCalendar(month: month, attendance: monthRecords),
          const SizedBox(height: 18),
          const Text('Attendance Details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.primary)),
          const SizedBox(height: 10),
          if (monthRecords.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No attendance recorded for this month.', style: TextStyle(color: Colors.grey)),
            )
          else
            ...monthRecords.reversed.map((item) {
              final isPresent = item['status']?.toString().trim().toLowerCase() == 'present';
              final date = DateTime.tryParse(item['attendance_date']?.toString() ?? '');
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        date == null ? '-' : DateFormat('dd-MM-yyyy').format(date),
                        style: const TextStyle(fontSize: 15, color: Color(0xFF374151)),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: (isPresent ? Colors.green : Colors.red).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        isPresent ? 'Present' : 'Absent',
                        style: TextStyle(
                          color: isPresent ? Colors.green.shade800 : Colors.red.shade800,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _SubjectCalendar extends StatelessWidget {
  final DateTime month;
  final List<Map<String, dynamic>> attendance;

  const _SubjectCalendar({required this.month, required this.attendance});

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
            return Container(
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
  final int present;
  final int absent;
  final String lastUpdatedDate;

  const _AttendanceSummaryCard({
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
          const Text('Overall Attendance', style: TextStyle(color: Color(0xFF000153), fontSize: 22, fontWeight: FontWeight.w800)),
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
              SizedBox(
                width: 120,
                height: 120,
                child: total == 0
                    ? const Center(child: Text('No Data'))
                    : PieChart(
                        PieChartData(
                          centerSpaceRadius: 0,
                          sectionsSpace: 1,
                          sections: [
                            PieChartSectionData(value: present.toDouble(), color: Colors.green, showTitle: false, radius: 54),
                            PieChartSectionData(value: absent.toDouble(), color: Colors.red, showTitle: false, radius: 54),
                          ],
                        ),
                      ),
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
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 16, color: Color(0xFF4B5563)),
        children: [
          TextSpan(text: '$label: ', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          TextSpan(text: value.toString()),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: const Color(0xFFE5E7EB)),
    boxShadow: [
      BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, 4)),
    ],
  );
}
