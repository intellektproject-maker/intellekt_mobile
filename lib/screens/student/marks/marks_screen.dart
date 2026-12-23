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
    final marks = await MarksService.getMarks(widget.rollNo);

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
      backgroundColor: const Color(0xFFECECEF),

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

      body: _isLoading
          ? const Center(
        child: AppLoader(),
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
              _SubjectMarksSection(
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
              ),

            if (_mathsMarks.isNotEmpty && _physicsMarks.isNotEmpty)
              const SizedBox(height: 36),

            if (_physicsMarks.isNotEmpty)
              _SubjectMarksSection(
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
              ),

            if (_mathsMarks.isEmpty && _physicsMarks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No marks available yet.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ),

            const SizedBox(height: 30),
          ],
        ),
      ),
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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF000153),
            fontSize: 28,
            fontWeight: FontWeight.w800,
          ),
        ),

        const SizedBox(height: 22),

        SizedBox(
          height: 58,

          child: ElevatedButton(
            onPressed: onViewReport,

            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF000153),
              foregroundColor: Colors.white,
              elevation: 0,

              padding: const EdgeInsets.symmetric(
                horizontal: 30,
              ),

              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),

            child: const Text(
              'View Report',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),

        const SizedBox(height: 24),

        Container(
          width: double.infinity,

          padding: const EdgeInsets.all(18),

          decoration: BoxDecoration(
            color: Colors.white,

            borderRadius: BorderRadius.circular(16),

            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: 0.08,
                ),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),

          child: marks.isEmpty
              ? const SizedBox(
                  height: 150,
                  child: Center(
                    child: Text(
                      'No records found',
                      style: TextStyle(fontSize: 18, color: Colors.grey),
                    ),
                  ),
                )
              : SizedBox(
                  height: 480,
                  child: _MarksTable(
                    marks: marks,
                    formatDate: formatDate,
                  ),
                ),
        ),
      ],
    );
  }
}

class _MarksTable extends StatelessWidget {
  final List<Map<String, dynamic>> marks;
  final String Function(dynamic) formatDate;

  const _MarksTable({
    required this.marks,
    required this.formatDate,
  });

  @override
  Widget build(BuildContext context) {
    const borderColor = Color(0xFFD9DFF0);
    const headerStyle = TextStyle(
      color: Colors.white,
      fontWeight: FontWeight.bold,
      fontSize: 18,
    );

    return Column(
      children: [
        Table(
          columnWidths: const {
            0: FlexColumnWidth(3.2),
            1: FlexColumnWidth(1.2),
          },
          border: TableBorder.all(color: borderColor, width: 1),
          children: const [
            TableRow(
              decoration: BoxDecoration(color: Color(0xFF000153)),
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 18),
                  child: Text('Portions', style: headerStyle),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 18),
                  child: Text('Marks', style: headerStyle),
                ),
              ],
            ),
          ],
        ),
        Expanded(
          child: Scrollbar(
            thumbVisibility: true,
            child: SingleChildScrollView(
              child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(3.2),
                  1: FlexColumnWidth(1.2),
                },
                border: TableBorder.all(color: borderColor, width: 1),
                children: marks.map((mark) {
                  final obtainedMarks = mark['marks_obtained']?.toString() ?? '-';
                  final totalMarks = mark['total_marks']?.toString() ?? '-';
                  final marksDisplay = obtainedMarks.toUpperCase() == 'A'
                      ? 'Absent'
                      : '$obtainedMarks / $totalMarks';
                  final portion = mark['portion']?.toString().trim();

                  return TableRow(
                    decoration: const BoxDecoration(color: Colors.white),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              portion == null || portion.isEmpty ? '-' : portion,
                              style: const TextStyle(
                                color: Color(0xFF182044),
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              formatDate(mark['test_date']),
                              style: const TextStyle(
                                fontSize: 15,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
                        child: Center(
                          child: Text(
                            marksDisplay,
                            style: const TextStyle(
                              color: Color(0xFF182044),
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
