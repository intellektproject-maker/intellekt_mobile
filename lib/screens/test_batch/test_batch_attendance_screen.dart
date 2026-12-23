import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/colors.dart';
import '../../providers/test_batch_provider.dart';

class TestBatchAttendanceScreen extends StatelessWidget {
  const TestBatchAttendanceScreen({super.key});

  String _formatDate(dynamic value) {
    if (value == null) return '-';
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return value.toString().split('T').first;
    return DateFormat('dd/MM/yyyy').format(parsed.toLocal());
  }

  String _formatDateTime(dynamic value) {
    if (value == null) return '-';
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return '-';
    return DateFormat('dd/MM/yyyy hh:mm:ss a').format(parsed.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TestBatchProvider>();
    final records = provider.attendance;
    final present = records.where((item) => item['status']?.toString().toLowerCase() == 'present').length;
    final total = records.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(backgroundColor: AppColors.primary, foregroundColor: Colors.white, title: const Text('Attendance')),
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
              records: _subjectRecords(records, 'Mathematics'),
              formatDate: _formatDate,
              formatDateTime: _formatDateTime,
            ),
          if (provider.isMathematicsRegistered && provider.isPhysicsRegistered)
            const SizedBox(height: 14),
          if (provider.isPhysicsRegistered)
            _SubjectCard(
              subject: 'Physics',
              icon: Icons.science_outlined,
              records: _subjectRecords(records, 'Physics'),
              formatDate: _formatDate,
              formatDateTime: _formatDateTime,
            ),
          if (!provider.isMathematicsRegistered && !provider.isPhysicsRegistered)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Text(
                'No registered subjects are available.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF6B7280)),
              ),
            ),        ],
      )),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  final String subject;
  final IconData icon;
  final List<Map<String, dynamic>> records;
  final String Function(dynamic) formatDate;
  final String Function(dynamic) formatDateTime;

  const _SubjectCard({required this.subject, required this.icon, required this.records, required this.formatDate, required this.formatDateTime});

  @override
  Widget build(BuildContext context) {
    final present = records.where((item) => item['status']?.toString().toLowerCase() == 'present').length;
    final total = records.length;
    final percentage = total > 0 ? present / total * 100 : 0.0;

    return Pressable(
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _SubjectAttendanceScreen(subject: subject, records: records, formatDate: formatDate, formatDateTime: formatDateTime),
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
              records.isEmpty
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
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(subject, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
                    const SizedBox(height: 5),
                    Text(
                      records.isEmpty ? 'No attendance records' : present.toString() + ' / ' + total.toString() + ' tests attended',
                      style: const TextStyle(color: Color(0xFF6B7280)),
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

class _SubjectAttendanceScreen extends StatelessWidget {
  final String subject;
  final List<Map<String, dynamic>> records;
  final String Function(dynamic) formatDate;
  final String Function(dynamic) formatDateTime;

  const _SubjectAttendanceScreen({required this.subject, required this.records, required this.formatDate, required this.formatDateTime});

  @override
  Widget build(BuildContext context) {
    final present = records.where((item) => item['status']?.toString().toLowerCase() == 'present').length;
    final total = records.length;
    final percentage = total > 0 ? present / total * 100 : 0.0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(subject + ' Attendance'),
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 4),
          const SizedBox(height: 22),
          const Text('Attendance Records', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 12),
          if (records.isEmpty)
            const RevealCard(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No attendance records are available yet.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF6B7280))),
              ),
            )
          else
            ...records.map((item) {
              final isPresent = item['status']?.toString().toLowerCase() == 'present';
              return RevealCard(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: Icon(isPresent ? Icons.check_circle_outline : Icons.cancel_outlined, color: isPresent ? Colors.green : Colors.red),
                  title: Text(item['test_code']?.toString() ?? '-', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                  subtitle: Text(
                    'Writing Date: ' + formatDate(item['attendance_date']) +
                    '\nDate/Time: ' + formatDateTime(item['edited_at'] ?? item['marked_at']),
                  ),
                  trailing: Text(item['status']?.toString() ?? '-', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isPresent ? Colors.green.shade700 : Colors.red.shade700)),
                ),
              );
            }),
        ],
      )),
    );
  }
}

  List<Map<String, dynamic>> _subjectRecords(
    List<Map<String, dynamic>> records,
    String subject,
  ) {
    return records.where((item) {
      final name = item['subject_name']?.toString().toLowerCase() ?? '';
      final code = item['test_code']?.toString().toUpperCase() ?? '';
      if (name.isNotEmpty) {
        return subject == 'Mathematics' ? name.contains('math') : name.contains('physics');
      }
      if (code.length >= 4) {
        return subject == 'Mathematics' ? code[3] == 'M' : code[3] == 'P';
      }
      return false;
    }).toList();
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
        Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.primary)),
      ]),
    ),
  );
}
