import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';
import '../../core/ui/error_notice.dart';
import '../../core/ui/motion.dart';
import '../../core/utils/readable_error.dart';
import 'manage_students_screen.dart';
import 'student_job.dart';
import 'test_batch_students_screen.dart';

class StudentDirectoryScreen extends StatefulWidget {
  final String userId;

  const StudentDirectoryScreen({super.key, required this.userId});

  @override
  State<StudentDirectoryScreen> createState() => _StudentDirectoryScreenState();
}

class _StudentDirectoryScreenState extends State<StudentDirectoryScreen> {
  final ApiClient _api = ApiClient();
  final TextEditingController _search = TextEditingController();

  List<Map<String, dynamic>> _students = [];
  bool _loading = true;
  // What could not be loaded (title) and why.
  Map<String, String> _errors = {};
  String _batchFilter = 'All';
  String _classBoardFilter = '';
  String _academicYearFilter = '';
  int _page = 1;

  static const int _pageSize = 10;

  String _value(dynamic value) => (value ?? '').toString().trim();

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadStudents() async {
    setState(() {
      _loading = true;
      _errors = {};
    });

    final errors = <String, String>{};
    final combined = <Map<String, dynamic>>[];

    try {
      final response = await _api.get('/students');
      if (response.data is List) {
        for (final item in response.data as List) {
          if (item is! Map) continue;
          final row = Map<String, dynamic>.from(item);
          row.remove('password');
          row['_student_type'] = 'Regular';
          combined.add(row);
        }
      } else {
        throw Exception('Unexpected student response.');
      }
    } catch (error) {
      errors['Could not load the regular students'] = readableError(error);
    }

    try {
      final response = await _api.get(
        '/test-batch/students',
        queryParameters: {'adminId': widget.userId},
      );
      final raw = response.data is Map ? response.data['students'] : null;
      if (raw is List) {
        for (final item in raw) {
          if (item is! Map) continue;
          final row = Map<String, dynamic>.from(item);
          row.remove('password');
          row['_student_type'] = 'Test Batch';
          combined.add(row);
        }
      } else {
        throw Exception('Unexpected student response.');
      }
    } catch (error) {
      errors['Could not load the Test Batch students'] = readableError(error);
    }
    // The same reason for both lists is said only once.
    if (errors.length == 2 && errors.values.toSet().length == 1) {
      final reason = errors.values.first;
      errors
        ..clear()
        ..['Could not load the students'] = reason;
    }

    if (!mounted) return;
    setState(() {
      _students = combined;
      _errors = errors;
      _page = 1;
      _loading = false;
    });
  }

  Future<void> _open(StudentJob job, Map<String, dynamic> student) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final changed = await openStudentJob(
      context,
      _value(student['_student_type']) == 'Test Batch'
          ? TestBatchStudentsScreen(
              adminId: widget.userId,
              job: job,
              jobStudent: student,
            )
          : ManageStudentsScreen(
              userId: widget.userId,
              job: job,
              jobStudents: [student],
            ),
    );
    if (changed && mounted) await _loadStudents();
    // The closed menu gives focus back to the search box.
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _export() => openStudentJob(
        context,
        ManageStudentsScreen(
          userId: widget.userId,
          job: StudentJob.export,
          jobStudents: _visibleStudents
              .where((row) => _value(row['_student_type']) == 'Regular')
              .toList(),
        ),
      );

  String _academicYear(Map<String, dynamic> student) {
    final from = _value(student['academic_year_from']);
    final to = _value(student['academic_year_to']);
    if (from.isNotEmpty && to.isNotEmpty) return '$from-$to';

    final roll = _value(student['roll_no']).toUpperCase();
    if (roll.startsWith('IA')) return '2026-2027';
    final prefix = RegExp(r'^(\d{2})').firstMatch(roll)?.group(1);
    if (prefix == null) return '';
    final start = 2000 + int.parse(prefix);
    return '$start-${start + 1}';
  }

  String _classBoardKey(Map<String, dynamic> student) {
    return '${_value(student['board'])}||${_value(student['class'])}';
  }

  List<String> get _classBoardOptions => _students
      .map(_classBoardKey)
      .where((key) => key != '||')
      .toSet()
      .toList()
    ..sort();

  List<String> get _academicYearOptions => _students
      .map(_academicYear)
      .where((year) => year.isNotEmpty)
      .toSet()
      .toList()
    ..sort();

  List<Map<String, dynamic>> get _visibleStudents {
    final query = _search.text.trim().toLowerCase();
    return _students.where((student) {
      final type = _value(student['_student_type']);
      final name = _value(student['name']).toLowerCase();
      final roll = _value(student['roll_no']).toLowerCase();
      final matchesQuery = query.isEmpty || name.contains(query) || roll.contains(query);
      final matchesType = _batchFilter == 'All' || type == _batchFilter;
      final matchesClassBoard = _classBoardFilter.isEmpty ||
          _classBoardKey(student) == _classBoardFilter;
      final matchesYear = _academicYearFilter.isEmpty ||
          _academicYear(student) == _academicYearFilter;
      return matchesQuery && matchesType && matchesClassBoard && matchesYear;
    }).toList();
  }

  int get _totalPages =>
      (_visibleStudents.length / _pageSize).ceil().clamp(1, 999999).toInt();

  List<Map<String, dynamic>> get _pageStudents {
    final start = (_page - 1) * _pageSize;
    return _visibleStudents.skip(start).take(_pageSize).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleStudents;
    final start = visible.isEmpty ? 0 : ((_page - 1) * _pageSize) + 1;
    final end = (_page * _pageSize).clamp(0, visible.length);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        title: const Text('Manage Students'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        actions: [
          IconButton(
            onPressed: _loading ? null : _export,
            icon: const Icon(Icons.file_download_outlined),
            tooltip: 'Export regular students',
          ),
          IconButton(
            onPressed: _loading ? null : _loadStudents,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: PageReveal(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            RevealCard(
              color: AppColors.surface,
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() => _page = 1),
                      decoration: const InputDecoration(
                        labelText: 'Search by name or roll number',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _batchFilter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Student Type',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All Students')),
                        DropdownMenuItem(value: 'Regular', child: Text('Regular')),
                        DropdownMenuItem(value: 'Test Batch', child: Text('Test Batch')),
                      ],
                      onChanged: (value) => setState(() {
                        _batchFilter = value ?? 'All';
                        _page = 1;
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _classBoardOptions.contains(_classBoardFilter)
                          ? _classBoardFilter
                          : '',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Class & Board',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('All Classes & Boards')),
                        ..._classBoardOptions.map((key) {
                          final parts = key.split('||');
                          final board = parts.first;
                          final className = parts.length > 1 ? parts[1] : '';
                          return DropdownMenuItem(
                            value: key,
                            child: Text('${board.isEmpty ? '' : '$board - '}$className'),
                          );
                        }),
                      ],
                      onChanged: (value) => setState(() {
                        _classBoardFilter = value ?? '';
                        _page = 1;
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _academicYearOptions.contains(_academicYearFilter)
                          ? _academicYearFilter
                          : '',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Academic Year',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                        ..._academicYearOptions.map((year) =>
                            DropdownMenuItem(value: year, child: Text(year))),
                      ],
                      onChanged: (value) => setState(() {
                        _academicYearFilter = value ?? '';
                        _page = 1;
                      }),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final error in _errors.entries)
              ErrorNotice(
                error.value,
                title: error.key,
                onRetry: _loadStudents,
                margin: const EdgeInsets.only(bottom: 10),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: AppLoader()),
              )
            else if (_students.isEmpty && _errors.isNotEmpty)
              const SizedBox.shrink()
            else if (visible.isEmpty)
              const RevealCard(
                color: AppColors.surface,
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No students match these filters.')),
                ),
              )
            else ...[
              ..._pageStudents.map((student) {
                final type = _value(student['_student_type']);
                final board = _value(student['board']);
                final className = _value(student['class']);
                final year = _academicYear(student);
                return RevealCard(
                  color: AppColors.surface,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _value(student['name']).isEmpty
                                    ? 'Student'
                                    : _value(student['name']),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                type,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            PopupMenuButton<StudentJob>(
                              tooltip: 'Edit or delete',
                              onSelected: (job) => _open(job, student),
                              itemBuilder: (_) => [
                                if (type == 'Test Batch')
                                  const PopupMenuItem(
                                    value: StudentJob.report,
                                    child: Text('Export Student Report (PDF)'),
                                  ),
                                const PopupMenuItem(
                                  value: StudentJob.edit,
                                  child: Text('Edit'),
                                ),
                                const PopupMenuItem(
                                  value: StudentJob.delete,
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text('Roll No: ${_value(student['roll_no'])}'),
                        const SizedBox(height: 4),
                        Text('Class: ${className.isEmpty ? '-' : className}'),
                        Text('Board: ${board.isEmpty ? '-' : board}'),
                        Text('Academic Year: ${year.isEmpty ? '-' : year}'),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing $start–$end of ${visible.length}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _page <= 1 ? null : () => setState(() => _page--),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('$_page / $_totalPages'),
                  IconButton(
                    onPressed: _page >= _totalPages
                        ? null
                        : () => setState(() => _page++),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
