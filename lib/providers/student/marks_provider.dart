import 'package:flutter/material.dart';

import '../../services/student/marks_service.dart';

class MarksProvider extends ChangeNotifier {
  List<Map<String, dynamic>> _marks = [];
  bool _isLoading = false;
  String? _error;

  List<Map<String, dynamic>> get marks => _marks;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> loadMarks(String rollNo) async {
    final studentId = rollNo.trim().toUpperCase();

    if (studentId.isEmpty) {
      _marks = [];
      _error = 'Student ID is missing.';
      notifyListeners();
      return;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _marks = await MarksService.getMarks(studentId);
    } catch (error) {
      _marks = [];
      _error = error.toString().replaceFirst(
        'Exception: ',
        '',
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  double get mathsAverage {
    return _calculateSubjectAverage(
      subjectId: 1,
      acceptedNames: const [
        'maths',
        'mathematics',
      ],
    );
  }

  double get physicsAverage {
    return _calculateSubjectAverage(
      subjectId: 2,
      acceptedNames: const [
        'physics',
      ],
    );
  }

  double _calculateSubjectAverage({
    required int subjectId,
    required List<String> acceptedNames,
  }) {
    final subjectMarks = _marks.where((mark) {
      final recordSubjectId = int.tryParse(
        mark['subject_id']?.toString() ?? '',
      );

      final subjectName = mark['subject_name']
          ?.toString()
          .trim()
          .toLowerCase();

      return recordSubjectId == subjectId ||
          acceptedNames.contains(subjectName);
    }).toList();

    if (subjectMarks.isEmpty) {
      return 0;
    }

    double percentageTotal = 0;

    for (final mark in subjectMarks) {
      final obtainedValue =
          mark['marks_obtained']?.toString().trim() ?? '';

      final totalMarks = double.tryParse(
        mark['total_marks']?.toString() ?? '',
      );

      final obtainedMarks =
      obtainedValue.toUpperCase() == 'A'
          ? 0.0
          : double.tryParse(obtainedValue);

      if (obtainedMarks == null ||
          totalMarks == null ||
          totalMarks <= 0) {
        continue;
      }

      percentageTotal +=
          (obtainedMarks / totalMarks) * 100;
    }

    return percentageTotal / subjectMarks.length;
  }

  double? overallPercentageForSubjects(List<dynamic> subjectIds) {
    final enrolledIds = subjectIds
        .map((id) => int.tryParse(id.toString()))
        .whereType<int>()
        .where((id) => id == 1 || id == 2)
        .toSet();

    if (enrolledIds.isEmpty) return null;

    double totalObtained = 0;
    double totalPossible = 0;

    for (final mark in _marks) {
      final subjectId = int.tryParse(mark['subject_id']?.toString() ?? '');
      if (subjectId == null || !enrolledIds.contains(subjectId)) continue;

      final obtainedText = mark['marks_obtained']?.toString().trim() ?? '';
      final total = double.tryParse(mark['total_marks']?.toString() ?? '');
      final obtained = obtainedText.toUpperCase() == 'A'
          ? 0.0
          : double.tryParse(obtainedText);

      if (obtained == null || total == null || total <= 0) continue;

      totalObtained += obtained;
      totalPossible += total;
    }

    if (totalPossible <= 0) return 0;
    return (totalObtained / totalPossible) * 100;
  }

  String dashboardValueForSubjects(List<dynamic> subjectIds) {
    final ids = subjectIds
        .map((id) => int.tryParse(id.toString()))
        .whereType<int>()
        .where((id) => id == 1 || id == 2)
        .toSet();

    final values = <String>[];
    if (ids.contains(1)) {
      values.add('Mathematics: ${mathsAverage.toStringAsFixed(1)}%');
    }
    if (ids.contains(2)) {
      values.add('Physics: ${physicsAverage.toStringAsFixed(1)}%');
    }
    return values.join('  |  ');
  }

  String dashboardSubtitleForSubjects(List<dynamic> subjectIds) {
    final ids = subjectIds
        .map((id) => int.tryParse(id.toString()))
        .whereType<int>()
        .where((id) => id == 1 || id == 2)
        .toSet();

    if (ids.length == 1 && ids.contains(1)) return 'Mathematics Average';
    if (ids.length == 1 && ids.contains(2)) return 'Physics Average';
    return 'Subject-wise Average';
  }

  String get dashboardValue {
    return 'M: ${mathsAverage.toStringAsFixed(1)}% | '
        'P: ${physicsAverage.toStringAsFixed(1)}%';
  }
}