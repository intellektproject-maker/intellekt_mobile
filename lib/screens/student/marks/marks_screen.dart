import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/constants/colors.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'report_screen.dart';
import '../../../services/student/marks_service.dart';
import '../../../services/student/student_service.dart';
import '../../../services/student/syllabus_service.dart';

class MarksScreen extends StatefulWidget {
  final String rollNo;

  const MarksScreen({
    super.key,
    required this.rollNo,
  });

  @override
  State<MarksScreen> createState() => _MarksScreenState();
}

class _MarksScreenState extends State<MarksScreen> {
  bool _isLoading = true;
  String? _error;

  List<Map<String, dynamic>> _mathsMarks = [];
  List<Map<String, dynamic>> _physicsMarks = [];
  List<Map<String, dynamic>> _syllabus = [];
  String _studentClass = '';
  String _studentBoard = '';

  @override
  void initState() {
    super.initState();
    _loadMarks();
  }

  Future<void> _loadMarks() async {
    if (_error != null) {
      setState(() {
        _error = null;
        _isLoading = true;
      });
    }

    final List<Map<String, dynamic>> marks;
    try {
      marks = await MarksService.getMarks(widget.rollNo);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = readableError(error, title: 'Could not load marks');
        _isLoading = false;
      });
      return;
    }

    Map<String, dynamic> student = {};
    List<Map<String, dynamic>> syllabus = [];

    try {
      student = await StudentService.getStudent(widget.rollNo);
    } catch (_) {
      // Marks remain available; the report will explain if profile data is missing.
    }

    try {
      syllabus = await SyllabusService.getSyllabus();
    } catch (_) {
      // Marks remain available; the report will show that syllabus data is unavailable.
    }

    if (!mounted) return;

    setState(() {
      _mathsMarks = marks
          .where(
            (mark) =>
        ['maths', 'mathematics'].contains(
          mark['subject_name']?.toString().trim().toLowerCase(),
        ),
      )
          .toList();

      _physicsMarks = marks
          .where(
            (mark) =>
        mark['subject_name']
            ?.toString()
            .toLowerCase() ==
            'physics',
      )
          .toList();

      _syllabus = syllabus;
      _studentClass = (student['class'] ?? student['class_name'] ?? '').toString().trim();
      _studentBoard = (student['board'] ?? student['student_board'] ?? '').toString().trim();
      _isLoading = false;
    });
  }

  String _formatDate(dynamic dateValue) {
    final date = DateTime.tryParse(
      dateValue?.toString() ?? '',
    );

    if (date == null) {
      return '-';
    }

    return DateFormat('dd/MM/yy').format(date);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      appBar: GradientAppBar(
        backgroundColor: const Color(0xFF000153),
        foregroundColor: Colors.white,
        elevation: 0,

        title: const Text(
          'Marks',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      body: PageReveal(child: _isLoading
          ? const SkeletonList(count: 5)
          : _error != null
          ? Center(
              child: SingleChildScrollView(
                child: AnimatedEmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load marks',
                  message: _error,
                  action: FilledButton.icon(
                    onPressed: _loadMarks,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                ),
              ),
            )
          : SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 32,
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            if (_mathsMarks.isNotEmpty)
              FadeSlideIn(child: _SubjectMarksSection(
                title: 'Mathematics',
                marks: _mathsMarks,
                formatDate: _formatDate,
                onViewReport: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReportScreen(
                        subjectName: 'Mathematics',
                        subjectId: 1,
                        className: _studentClass,
                        board: _studentBoard,
                        chapterSyllabus: _syllabus,
                        marks: _mathsMarks,
                      ),
                    ),
                  );
                },
              )),

            if (_mathsMarks.isNotEmpty && _physicsMarks.isNotEmpty)
              const SizedBox(height: 36),

            if (_physicsMarks.isNotEmpty)
              FadeSlideIn(index: 2, child: _SubjectMarksSection(
                title: 'Physics',
                marks: _physicsMarks,
                formatDate: _formatDate,
                onViewReport: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReportScreen(
                        subjectName: 'Physics',
                        subjectId: 2,
                        className: _studentClass,
                        board: _studentBoard,
                        chapterSyllabus: _syllabus,
                        marks: _physicsMarks,
                      ),
                    ),
                  );
                },
              )),

            if (_mathsMarks.isEmpty && _physicsMarks.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: AnimatedEmptyState(
                  icon: Icons.menu_book_rounded,
                  title: 'No marks yet',
                  message: 'No marks available yet. They will appear here after your tests.',
                ),
              ),

            const SizedBox(height: 30),
          ],
        ),
      )),
    );
  }
}

class _SubjectMarksSection extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> marks;
  final VoidCallback onViewReport;
  final String Function(dynamic) formatDate;

  const _SubjectMarksSection({
    required this.title,
    required this.marks,
    required this.onViewReport,
    required this.formatDate,
  });

  double? _ratio(Map<String, dynamic> mark) {
    final got = double.tryParse(mark['marks_obtained']?.toString() ?? '');
    final total = double.tryParse(mark['total_marks']?.toString() ?? '');
    if (got == null || total == null || total <= 0) return null;
    return (got / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final ratios = marks.map(_ratio).whereType<double>().toList();
    final average = ratios.isEmpty ? null : ratios.reduce((a, b) => a + b) / ratios.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: AppTones.header,
            borderRadius: BorderRadius.circular(26),
            boxShadow: AppTones.depth(2),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${marks.length} test${marks.length == 1 ? '' : 's'}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    Pressable(
                      onTap: onViewReport,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.insights_rounded, color: AppColors.primary, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'View Report',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (average != null)
                ProgressRing(
                  value: average,
                  size: 96,
                  stroke: 9,
                  color: Colors.white,
                  trackColor: Colors.white24,
                  textColor: Colors.white,
                  label: 'average',
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (marks.isEmpty)
          const AnimatedEmptyState(
            icon: Icons.inbox_rounded,
            title: 'No records found',
          )
        else
          ...staggered([
            for (final mark in marks)
              _MarkRow(
                mark: mark,
                ratio: _ratio(mark),
                formatDate: formatDate,
              ),
          ], start: 1),
      ],
    );
  }
}

class _MarkRow extends StatelessWidget {
  final Map<String, dynamic> mark;
  final double? ratio;
  final String Function(dynamic) formatDate;

  const _MarkRow({required this.mark, required this.ratio, required this.formatDate});

  @override
  Widget build(BuildContext context) {
    final obtained = mark['marks_obtained']?.toString() ?? '-';
    final total = mark['total_marks']?.toString() ?? '-';
    final absent = obtained.toUpperCase() == 'A';
    final portion = mark['portion']?.toString().trim();
    final r = ratio ?? 0;
    final barColor = absent
        ? AppColors.error
        : r >= 0.75
            ? AppColors.success
            : r >= 0.5
                ? AppTones.royal
                : const Color(0xFFE08A1E);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTones.haze, width: 1.2),
        boxShadow: AppTones.depth(0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      portion == null || portion.isEmpty ? '-' : portion,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.event_rounded, size: 14, color: AppColors.textSecondary),
                        const SizedBox(width: 4),
                        Text(
                          formatDate(mark['test_date']),
                          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  absent ? 'Absent' : '$obtained / $total',
                  style: TextStyle(
                    color: barColor,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          if (!absent && ratio != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: r),
                duration: AppMotion.slow,
                curve: AppMotion.emphasized,
                builder: (context, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 7,
                  backgroundColor: AppTones.haze,
                  valueColor: AlwaysStoppedAnimation(barColor),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
