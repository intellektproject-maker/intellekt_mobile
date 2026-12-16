import 'package:flutter/material.dart';

import '../core/constants/colors.dart';

/// Filters Regular Batch students by the two-digit academic-year prefix
/// at the beginning of their roll number (for example, 27IAT001).
class AcademicYearPrefixFilter extends StatelessWidget {
  final String selectedYear;
  final ValueChanged<String?>? onChanged;

  const AcademicYearPrefixFilter({
    super.key,
    required this.selectedYear,
    required this.onChanged,
  });

  static List<String> get years {
    final current = DateTime.now().year;
    return List.generate(current + 5 - 2020 + 1, (index) => '${2020 + index}-${2021 + index}');
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppColors.surface,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DropdownButtonFormField<String>(
          value: selectedYear,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Academic Year',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('All Academic Years')),
            ...years.map((year) => DropdownMenuItem(
              value: year,
              child: Text(year),
            )),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

bool matchesAcademicYearPrefix(String rollNo, String selectedYear) {
  if (selectedYear.isEmpty) return true;

  final normalizedRoll = rollNo.trim().toUpperCase();
  final normalizedYear = selectedYear.replaceAll('–', '-').trim();

  // The legacy 2026-2027 Regular Batch uses IA-prefixed roll numbers.
  if (normalizedYear == '2026-2027') {
    return normalizedRoll.startsWith('IA');
  }

  // From 2027-2028 onward, the first two roll-number digits identify
  // the academic-year start (for example, 27... for 2027-2028).
  final yearStart = normalizedYear.split('-').first;
  if (yearStart.length < 2) return false;
  final prefix = yearStart.substring(yearStart.length - 2);
  return normalizedRoll.startsWith(prefix);
}

List<Map<String, dynamic>> filterStudentsByAcademicYearPrefix(
  List<Map<String, dynamic>> students,
  String selectedYear,
) {
  return students.where((student) => matchesAcademicYearPrefix(
    (student['roll_no'] ?? '').toString(),
    selectedYear,
  )).toList();
}
