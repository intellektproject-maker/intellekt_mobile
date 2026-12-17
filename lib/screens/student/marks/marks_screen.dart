import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'report_screen.dart';
import '../../../services/student/marks_service.dart';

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

  @override
  void initState() {
    super.initState();
    _loadMarks();
  }

  Future<void> _loadMarks() async {
    final marks = await MarksService.getMarks(widget.rollNo);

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

      appBar: AppBar(
        backgroundColor: const Color(0xFF000153),
        foregroundColor: Colors.white,
        elevation: 0,

        title: const Text(
          'INTELLEKT',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      body: _isLoading
          ? const Center(
        child: CircularProgressIndicator(),
      )
          : SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 32,
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            const Text(
              'Marks',
              style: TextStyle(
                color: Color(0xFF000153),
                fontSize: 36,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 38),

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

        const SizedBox(height: 18),

        Builder(
          builder: (context) {
            double obtained = 0;
            double maximum = 0;
            for (final mark in marks) {
              final score = double.tryParse(mark['marks_obtained']?.toString() ?? '');
              final total = double.tryParse(mark['total_marks']?.toString() ?? '');
              if (score != null && total != null && total > 0) {
                obtained += score;
                maximum += total;
              }
            }
            final percentage = maximum > 0 ? obtained / maximum * 100 : null;
            return Text(
              percentage == null
                  ? 'Percentage: -'
                  : 'Overall: ${obtained.toStringAsFixed(obtained % 1 == 0 ? 0 : 2)} / ${maximum.toStringAsFixed(maximum % 1 == 0 ? 0 : 2)}  •  ${percentage.toStringAsFixed(1)}%',
              style: const TextStyle(
                color: Color(0xFF000153),
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            );
          },
        ),

        const SizedBox(height: 12),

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
                style: TextStyle(
                  color: Colors.grey,
                ),
              ),
            ),
          )
              : SizedBox(
            height: 420,
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                child: _MarksTable(
                  marks: marks,
                  formatDate: formatDate,
                ),
              ),
            ),
          ), // <-- Missing closing ), for SizedBox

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
    return DataTable(
      headingRowColor: WidgetStateProperty.all(
        const Color(0xFFE5E7EB),
      ),
      border: TableBorder.all(
        color: Colors.black54,
        width: 1,
      ),
      columnSpacing: 18,
      horizontalMargin: 10,
      dataRowMinHeight: 58,
      dataRowMaxHeight: 70,
      headingTextStyle: const TextStyle(
        color: Colors.black,
        fontWeight: FontWeight.bold,
        fontSize: 15,
      ),
      dataTextStyle: const TextStyle(
        color: Colors.black87,
        fontSize: 14,
      ),
      columns: const [
        DataColumn(
          label: Text('Portions'),
        ),
        DataColumn(
          label: Text('Marks'),
        ),
      ],
      rows: marks.map((mark) {
        final obtainedMarks =
            mark['marks_obtained']?.toString() ?? '-';

        final totalMarks =
            mark['total_marks']?.toString() ?? '-';

        final marksDisplay =
        obtainedMarks.toUpperCase() == 'A'
            ? 'Absent'
            : '$obtainedMarks / $totalMarks';
        final portion = mark['portion']?.toString().trim();

        return DataRow(
          cells: [
            DataCell(
              SizedBox(
                width: 190,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(portion == null || portion.isEmpty ? '-' : portion),
                    const SizedBox(height: 4),
                    Text(
                      formatDate(mark['test_date']),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            DataCell(
              Text(
                marksDisplay,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}
