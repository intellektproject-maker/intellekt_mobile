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
    return List.generate(current + 5 - 2020 + 1, (index) => (2020 + index).toString());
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
              child: Text('$year–${(int.parse(year) + 1).toString().substring(2)}'),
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
  final prefix = selectedYear.length >= 2
      ? selectedYear.substring(selectedYear.length - 2)
      : selectedYear;
  return rollNo.trim().toUpperCase().startsWith(prefix);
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
