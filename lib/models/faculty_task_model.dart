class FacultyTaskModel {
  final int id;
  final String facultyId;
  final String facultyName;
  final String className;
  final String subjectName;
  final String testCode;
  final String totalTestNote;
  final String otherTasks;
  final String? dueDate;
  final String priority;
  final String taskType;
  final bool isCompleted;
  final String assignedBy;
  final String? completedAt;

  const FacultyTaskModel({
    required this.id,
    required this.facultyId,
    required this.facultyName,
    required this.className,
    required this.subjectName,
    this.testCode = '',
    required this.totalTestNote,
    required this.otherTasks,
    required this.dueDate,
    required this.priority,
    required this.taskType,
    required this.isCompleted,
    required this.assignedBy,
    required this.completedAt,
  });

  factory FacultyTaskModel.fromJson(Map<String, dynamic> json) {
    return FacultyTaskModel(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      facultyId: json['faculty_id']?.toString() ?? '',
      facultyName: json['faculty_name']?.toString() ?? '',
      className: json['class_name']?.toString() ?? '',
      subjectName: json['subject_name']?.toString() ?? '',
      testCode: json['test_code']?.toString() ?? '',
      totalTestNote: json['total_test_note']?.toString() ?? '',
      otherTasks: json['other_tasks']?.toString() ?? '',
      dueDate: json['due_date']?.toString(),
      priority: json['priority']?.toString() ?? 'Medium',
      taskType: json['task_type']?.toString() ?? 'Weekly',
      isCompleted: json['is_completed'] == true,
      assignedBy: json['assigned_by']?.toString() ?? '',
      completedAt: json['completed_at']?.toString(),
    );
  }

  /// Due date for display, e.g. "23 Dec 2026". The server sends DATE
  /// columns as "2026-12-23T00:00:00.000Z"; only the calendar date is used.
  String? get dueDateLabel {
    final raw = dueDate?.trim();
    if (raw == null || raw.isEmpty) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    if (match == null) return raw;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final month = int.parse(match.group(2)!);
    if (month < 1 || month > 12) return raw;
    return '${int.parse(match.group(3)!)} ${months[month - 1]} ${match.group(1)}';
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'faculty_id': facultyId,
      'faculty_name': facultyName,
      'class_name': className,
      'subject_name': subjectName,
      'test_code': testCode,
      'total_test_note': totalTestNote,
      'other_tasks': otherTasks,
      'due_date': dueDate,
      'priority': priority,
      'task_type': taskType,
      'is_completed': isCompleted,
      'assigned_by': assignedBy,
      'completed_at': completedAt,
    };
  }

  bool get isOverdue {
    if (dueDate == null || dueDate!.isEmpty || isCompleted) {
      return false;
    }

    final due = DateTime.tryParse(dueDate!);

    if (due == null) {
      return false;
    }

    final now = DateTime.now();

    final today = DateTime(
      now.year,
      now.month,
      now.day,
    );

    final dueDay = DateTime(
      due.year,
      due.month,
      due.day,
    );

    return dueDay.isBefore(today);
  }

  bool get isDueToday {
    if (dueDate == null || dueDate!.isEmpty || isCompleted) {
      return false;
    }

    final due = DateTime.tryParse(dueDate!);

    if (due == null) {
      return false;
    }

    final now = DateTime.now();

    return now.year == due.year &&
        now.month == due.month &&
        now.day == due.day;
  }

  // ==========================================================
  // DUMMY TASK DATA FOR UI DEVELOPMENT
  // ==========================================================

  static List<FacultyTaskModel> get dummyTasks {
    final now = DateTime.now();

    final yesterday = now.subtract(
      const Duration(days: 1),
    );

    final tomorrow = now.add(
      const Duration(days: 1),
    );

    final nextWeek = now.add(
      const Duration(days: 7),
    );

    return [
      FacultyTaskModel(
        id: 1,
        facultyId: 'IG001',
        facultyName: 'Admin User',
        className: 'Class 10',
        subjectName: 'MAT101',
        totalTestNote: 'Prepare weekly mathematics test',
        otherTasks: 'Upload marks after correction',
        dueDate: _formatDate(tomorrow),
        priority: 'High',
        taskType: 'Weekly',
        isCompleted: false,
        assignedBy: 'IG001',
        completedAt: null,
      ),

      FacultyTaskModel(
        id: 2,
        facultyId: 'IG001',
        facultyName: 'Admin User',
        className: 'Class 12',
        subjectName: 'PHY201',
        totalTestNote: 'Complete physics test correction',
        otherTasks: '',
        dueDate: _formatDate(yesterday),
        priority: 'High',
        taskType: 'Weekly',
        isCompleted: false,
        assignedBy: 'IG002',
        completedAt: null,
      ),

      FacultyTaskModel(
        id: 3,
        facultyId: 'IG001',
        facultyName: 'Admin User',
        className: 'Class 11',
        subjectName: 'CHE105',
        totalTestNote: 'Update chemistry marks',
        otherTasks: 'Verify absent students',
        dueDate: _formatDate(now),
        priority: 'Medium',
        taskType: 'Weekly',
        isCompleted: false,
        assignedBy: 'IG002',
        completedAt: null,
      ),

      FacultyTaskModel(
        id: 4,
        facultyId: 'IG001',
        facultyName: 'Admin User',
        className: 'Class 9',
        subjectName: 'ENG110',
        totalTestNote: 'Prepare English worksheet',
        otherTasks: '',
        dueDate: _formatDate(nextWeek),
        priority: 'Low',
        taskType: 'Weekly',
        isCompleted: true,
        assignedBy: 'IG001',
        completedAt: _formatDate(now),
      ),

      FacultyTaskModel(
        id: 5,
        facultyId: 'IG001',
        facultyName: 'Admin User',
        className: 'Class 10',
        subjectName: '',
        totalTestNote: '',
        otherTasks: 'Check student attendance records',
        dueDate: null,
        priority: 'High',
        taskType: 'Daily',
        isCompleted: false,
        assignedBy: 'IG001',
        completedAt: null,
      ),

      FacultyTaskModel(
        id: 6,
        facultyId: 'IG001',
        facultyName: 'Admin User',
        className: 'Class 12',
        subjectName: '',
        totalTestNote: '',
        otherTasks: 'Contact parents regarding absentees',
        dueDate: null,
        priority: 'High',
        taskType: 'Daily',
        isCompleted: true,
        assignedBy: 'IG002',
        completedAt: _formatDate(now),
      ),
    ];
  }

  static String _formatDate(DateTime date) {
    final year = date.year.toString();

    final month = date.month
        .toString()
        .padLeft(2, '0');

    final day = date.day
        .toString()
        .padLeft(2, '0');

    return '$year-$month-$day';
  }
}