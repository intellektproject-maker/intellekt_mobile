import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/colors.dart';
import '../../providers/test_batch_provider.dart';

({double obtained, double maximum}) _scoredTotals(
  List<Map<String, dynamic>> marks,
) {
  double obtained = 0;
  double maximum = 0;
  for (final mark in marks) {
    final score = double.tryParse(
      mark['marks_obtained']?.toString().trim() ?? '',
    );
    final total = double.tryParse(mark['total_marks']?.toString() ?? '');
    if (score == null || total == null || total <= 0) continue;
    obtained += score;
    maximum += total;
  }
  return (obtained: obtained, maximum: maximum);
}

class TestBatchMarksScreen extends StatelessWidget {
  const TestBatchMarksScreen({super.key});

  List<Map<String, dynamic>> _subjectMarks(
    List<Map<String, dynamic>> marks,
    String subject,
  ) {
    final key = subject.toLowerCase();
    return marks.where((mark) {
      final name = mark['subject_name']?.toString().toLowerCase() ?? '';
      return name.contains(key);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TestBatchProvider>();
    final marks = provider.marks;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(backgroundColor: AppColors.primary, foregroundColor: Colors.white, title: const Text('Marks')),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 4),
          const Text(
            'Select Subject',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.primary),
          ),
          const SizedBox(height: 12),
          if (provider.isMathematicsRegistered)
            _SubjectCard(
              subject: 'Mathematics',
              icon: Icons.calculate_outlined,
              marks: _subjectMarks(marks, 'math'),
            ),
          if (provider.isMathematicsRegistered && provider.isPhysicsRegistered)
            const SizedBox(height: 14),
          if (provider.isPhysicsRegistered)
            _SubjectCard(
              subject: 'Physics',
              icon: Icons.science_outlined,
              marks: _subjectMarks(marks, 'physics'),
            ),
          if (!provider.isMathematicsRegistered && !provider.isPhysicsRegistered)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Text(
                'No registered subjects are available.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF6B7280)),
              ),
            ),
        ],
      )),
    );
  }

  String _display(double value) => value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(2);
}

class _SubjectCard extends StatelessWidget {
  final String subject;
  final IconData icon;
  final List<Map<String, dynamic>> marks;

  const _SubjectCard({
    required this.subject,
    required this.icon,
    required this.marks,
  });

  String _display(double value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final totals = _scoredTotals(marks);
    final obtained = totals.obtained;
    final maximum = totals.maximum;
    final percentage = maximum > 0 ? obtained / maximum * 100 : 0.0;

    return Pressable(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _SubjectMarksScreen(
            subject: subject,
            marks: marks,
          ),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTones.haze, width: 1.2),
          boxShadow: AppTones.depth(),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              marks.isEmpty || maximum <= 0
                  ? Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [AppTones.royal, AppColors.primary]),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(icon, color: Colors.white, size: 30),
                    )
                  : ProgressRing(value: percentage / 100, size: 70, stroke: 7),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subject,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      marks.isEmpty
                          ? 'No marks available'
                          : marks.length.toString() +
                              (marks.length == 1 ? ' test' : ' tests'),
                      style: const TextStyle(color: Color(0xFF6B7280)),
                    ),
                    if (marks.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          _display(obtained) +
                              ' / ' +
                              _display(maximum) +
                              '  •  ' +
                              percentage.toStringAsFixed(1) +
                              '%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: AppTones.periwinkle),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubjectMarksScreen extends StatelessWidget {
  final String subject;
  final List<Map<String, dynamic>> marks;

  const _SubjectMarksScreen({
    required this.subject,
    required this.marks,
  });

  String _display(double value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TestBatchProvider>();
    final totals = _scoredTotals(marks);
    final obtained = totals.obtained;
    final maximum = totals.maximum;
    final percentage = maximum > 0 ? obtained / maximum * 100 : 0.0;

    bool hasAttendanceMismatch(Map<String, dynamic> mark) {
      final code = (mark['test_code'] ?? '').toString().trim().toUpperCase();
      final isAbsentInMarks = (mark['marks_obtained'] ?? '').toString().trim().toUpperCase() == 'A';
      if (!isAbsentInMarks || code.isEmpty) return false;
      return provider.attendance.any((attendance) =>
        (attendance['test_code'] ?? '').toString().trim().toUpperCase() == code &&
        (attendance['status'] ?? '').toString().trim().toLowerCase() == 'present');
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(subject + ' Marks'),
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _SummaryCard(
            title: 'Percentage',
            value: percentage.toStringAsFixed(1) + '%',
          ),
          const SizedBox(height: 22),
          const SizedBox(height: 8),
          if (marks.isEmpty)
            const _EmptyCard(message: 'No marks are available yet.')
          else
            ...marks.map((mark) => _MarkCard(
              mark: mark,
              attendanceMismatch: hasAttendanceMismatch(mark),
            )),
        ],
      )),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  const _SummaryCard({required this.title, required this.value});

  @override
  Widget build(BuildContext context) => RevealCard(
    elevation: 2,
    child: Padding(
      padding: const EdgeInsets.all(17),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: Color(0xFF6B7280))),
        const SizedBox(height: 7),
        CountUpText(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
      ]),
    ),
  );
}

class _MarkCard extends StatelessWidget {
  final Map<String, dynamic> mark;
  final bool attendanceMismatch;
  const _MarkCard({required this.mark, this.attendanceMismatch = false});

  double _number(dynamic value) => double.tryParse(value?.toString() ?? '') ?? 0;
  String _display(dynamic value) {
    final raw = value?.toString().trim() ?? '';
    if (raw.isEmpty) return 'Pending';
    if (raw.toUpperCase() == 'A') return 'Absent';
    final number = double.tryParse(raw);
    if (number == null) return 'Pending';
    return number % 1 == 0 ? number.toInt().toString() : number.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final subject = mark['subject_name']?.toString() ?? 'Subject';
    final code = mark['test_code']?.toString() ?? '-';


    return RevealCard(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(
            children: [
              const Icon(Icons.assignment_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  code,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          if (attendanceMismatch) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade300),
              ),
              child: Text(
                'Data mismatch – attendance is Present but marks are Absent. Please contact admin.',
                style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          if (mark['portion']?.toString().trim().isNotEmpty == true) ...[
            const SizedBox(height: 6),
            Text(
              'Portion: ' + mark['portion'].toString(),
              style: const TextStyle(
                color: Color(0xFF4B5563),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            mark['marks_obtained']?.toString().trim().toUpperCase() == 'A'
                ? 'Absent'
                : mark['marks_obtained'] == null || mark['marks_obtained'].toString().trim().isEmpty
                    ? 'Marks pending'
                    : '${_display(mark['marks_obtained'])} / ${_display(mark['total_marks'])}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),

        ]),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(color: Color(0xFF6B7280))),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
    ]),
  );
}

class _EmptyCard extends StatelessWidget {
  final String message;
  const _EmptyCard({required this.message});

  @override
  Widget build(BuildContext context) => RevealCard(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF6B7280))),
    ),
  );
}
