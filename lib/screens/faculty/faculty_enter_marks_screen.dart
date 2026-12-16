import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;

import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';
import '../../widgets/marks_entry_input_formatter.dart';
import '../../widgets/academic_year_prefix_filter.dart';

class FacultyEnterMarksScreen extends StatefulWidget {
  final String facultyId;
  const FacultyEnterMarksScreen({super.key, required this.facultyId});

  @override
  State<FacultyEnterMarksScreen> createState() => _FacultyEnterMarksScreenState();
}

class _RegularMarkStudent {
  final String rollNo;
  final String name;
  final TextEditingController marks = TextEditingController();

  _RegularMarkStudent({required this.rollNo, required this.name});

  void dispose() => marks.dispose();
}

class _FacultyEnterMarksScreenState extends State<FacultyEnterMarksScreen> {
  final ApiClient _api = ApiClient();
  final TextEditingController _testCode = TextEditingController();
  final TextEditingController _chapter = TextEditingController();
  final TextEditingController _portions = TextEditingController();
  List<_RegularMarkStudent> _students = [];
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _subjects = [];
  String? _classKey;
  String? _subject;
  String _academicYear = '';

  String get _selectedBoard => (_classKey ?? '').split('||').first;
  String get _selectedClass => (_classKey ?? '').split('||').length > 1 ? (_classKey ?? '').split('||')[1] : '';
  Map<String, dynamic>? _test;
  DateTime _testDate = DateTime.now();
  bool _hasExistingMarks = false, _editingExisting = false;
  Map<String, Map<String, dynamic>> _approvedEditRequests = {};
  Map<String, Map<String, dynamic>> _pendingEditRequests = {};
  Map<String, dynamic>? _overallEditRequest;
  final Map<String, Map<String, dynamic>> _markAuditByRoll = {};
  bool get _isAdmin => const {'IG001','IG002'}.contains(widget.facultyId.trim().toUpperCase());
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _message;
  String? _chapterError;
  String? _portionsError;
  final Map<String, String> _markErrorsByRoll = {};

  @override
  void initState() {
    super.initState();
    _loadClasses();
    _loadSubjects();
  }

  Future<void> _loadClasses() async {
    try {
      final response = await _api.get('/classes');
      if (!mounted) return;
      setState(() {
        _classes = response.data is List
            ? (response.data as List).whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList()
            : [];
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    }
  }
  Future<void> _loadSubjects() async {
    try {
      final response = await _api.get('/subjects');
      if (!mounted) return;
      final rows = response.data is List
          ? (response.data as List).whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row)).toList()
          : <Map<String, dynamic>>[];
      final supported = rows.where((row) {
        final name = (row['subject_name'] ?? '').toString().toLowerCase();
        return name.contains('math') || name.contains('physics');
      }).toList();
      setState(() {
        _subjects = supported;
        _subject = supported.isEmpty ? null : (supported.first['subject_id'] ?? '').toString();
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    }
  }

  String _selectedSubjectName() {
    for (final row in _subjects) {
      if ((row['subject_id'] ?? '').toString() == _subject) {
        return (row['subject_name'] ?? '').toString();
      }
    }
    return '';
  }

  @override
  void dispose() {
    _testCode.dispose();
    _chapter.dispose();
    _portions.dispose();
    for (final student in _students) {
      student.dispose();
    }
    super.dispose();
  }

  String _friendlyError(Object error, {bool saving = false}) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      final data = error.response?.data;
      final detail = data is Map ? (data['error'] ?? data['message'])?.toString().toLowerCase() ?? '' : '';
      if (detail.contains('pending') || detail.contains('approved') || detail.contains('edit request')) {
        return 'An edit request for this student or the overall test is already pending or approved.';
      }
      if (detail.contains('already taken') || detail.contains('duplicate')) {
        return 'This test code is already taken. Please enter a different test code.';
      }
      if (status == 409) return 'This record cannot be changed right now. Refresh and try again.';
      if (detail.contains('invalid test code') || detail.contains('test code format')) {
        return 'The test code is invalid. Please check it and try again.';
      }
      if (detail.contains('no students') || status == 404) {
        return 'No eligible students were found for this test code.';
      }
      if (status == 403) return 'You do not have permission to enter marks.';
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.connectionError) {
        return 'Could not connect. Please check your connection and try again.';
      }
    }
    return saving
        ? 'Could not save marks. Your entries are still here; please try again.'
        : 'Could not load students. Please check the test code and try again.';
  }

  String get _testDateString => '${_testDate.year.toString().padLeft(4, '0')}-${_testDate.month.toString().padLeft(2, '0')}-${_testDate.day.toString().padLeft(2, '0')}';

  Future<void> _pickTestDate() async {
    final picked = await showDatePicker(context: context, initialDate: _testDate, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _testDate = picked);
  }

  Future<void> _requestMarkEdit(_RegularMarkStudent student) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Request marks edit - ${student.rollNo}'),
        content: const Text('Request admin approval to edit this student’s saved marks?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Request edit')),
        ],
      ),
    );
    if (confirmed != true) return;
    final rollKey = student.rollNo.trim().toUpperCase();
    if (mounted) setState(() {
      _pendingEditRequests[rollKey] = {'status': 'Pending'};
      _error = null;
      _message = 'Edit request submitted. Marks are locked while waiting for admin approval.';
    });
    try {
      await _api.post('/record-edit-requests', data: {
        'facultyId': widget.facultyId,
        'recordType': 'marks',
        'roll_no': student.rollNo,
        'test_code': _testCode.text.trim().toUpperCase(),
        'requested_value': 'EDIT_PERMISSION',
      });
      if (mounted) setState(() {
        _error = null;
        _message = 'Edit permission request sent to the admin. Marks remain locked until approval.';
      });
    } catch (error) {
      if (mounted) setState(() {
        _pendingEditRequests.remove(rollKey);
        _error = _friendlyError(error, saving: true);
      });
    }
  }

  Future<void> _requestOverallMarkEdit() async {
    if (!_hasExistingMarks || _testCode.text.trim().isEmpty) {
      setState(() => _error = 'Load a test with saved marks before requesting overall edit access.');
      return;
    }
    final currentStatus = (_overallEditRequest?['status'] ?? '').toString();
    if (currentStatus == 'Pending') {
      setState(() => _message = 'An overall edit request is already pending with the admin.');
      return;
    }
    if (currentStatus == 'Approved') {
      setState(() => _message = 'Overall edit access is already approved for this test.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Request overall marks edit'),
        content: Text('Request admin approval to edit saved marks for every student in test ${_testCode.text.trim().toUpperCase()}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Request edit')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final code = _testCode.text.trim().toUpperCase();
      await _api.post('/record-edit-requests', data: {
        'facultyId': widget.facultyId,
        'recordType': 'marks',
        'roll_no': '*',
        'test_code': code,
        'requested_value': 'BULK_EDIT',
      });
      await _loadStudents();
      if (mounted) setState(() {
        _error = null;
        _message = 'Overall edit request sent to the admin for test $code.';
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error, saving: true));
    }
  }

  Future<void> _saveOverallApprovedMarks() async {
    final request = _overallEditRequest;
    if (request == null || request['status'] != 'Approved') {
      setState(() => _error = 'Admin approval is required before editing the entire test.');
      return;
    }
    final changed = <_RegularMarkStudent>[];
    for (final student in _students) {
      final key = student.rollNo.trim().toUpperCase();
      final oldValue = (_markAuditByRoll[key]?['marks_obtained'] ?? '').toString().trim().toUpperCase();
      final newValue = student.marks.text.trim().toUpperCase();
      if (newValue.isEmpty) {
        setState(() => _error = 'Enter marks or A for absent for ${student.rollNo}.');
        return;
      }
      if (newValue != 'A') {
        final number = int.tryParse(newValue);
        final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
        if (number == null || number < 0 || (maxMarks != null && number > maxMarks)) {
          setState(() => _error = 'Enter valid marks for ${student.rollNo}; marks cannot exceed the test maximum.');
          return;
        }
      }
      if (newValue != oldValue) changed.add(student);
    }
    if (changed.isEmpty) {
      setState(() => _message = 'No marks have been changed.');
      return;
    }
    if (!await _confirmSubmit()) return;
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      for (final student in changed) {
        await _api.post('/record-edit-requests/${request['id']}/apply', data: {
          'facultyId': widget.facultyId,
          'roll_no': student.rollNo.trim().toUpperCase(),
          'newValue': student.marks.text.trim().toUpperCase(),
        });
      }
      await _api.post('/record-edit-requests/${request['id']}/finish', data: {
        'facultyId': widget.facultyId,
      });
      await _loadStudents();
      if (mounted) setState(() {
        _error = null;
        _message = 'All approved marks changes were saved successfully.';
      });
    } catch (error) {
      if (mounted) {
        await _loadStudents();
        setState(() => _error = _friendlyError(error, saving: true));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _applyApprovedMarkEdit(_RegularMarkStudent student) async {
    final key = student.rollNo.trim().toUpperCase();
    final request = _approvedEditRequests[key];
    if (request == null) return;
    final value = student.marks.text.trim().toUpperCase();
    if (value.isEmpty) {
      setState(() => _error = 'Enter marks or A for absent.');
      return;
    }
    try {
      await _api.post('/record-edit-requests/${request['id']}/apply', data: {
        'facultyId': widget.facultyId,
        'newValue': value,
      });
      if (!mounted) return;
      setState(() {
        _approvedEditRequests.remove(key);
        _message = 'Approved marks edit saved for ${student.rollNo}.';
        _error = null;
      });
      await _loadStudents();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error, saving: true));
    }
  }

  Future<void> _changeAcademicYear(String? value) async {
    if (value == null || value == _academicYear) return;
    setState(() {
      _academicYear = value;
      for (final student in _students) { student.dispose(); }
      _students = [];
      _markAuditByRoll.clear();
      _approvedEditRequests = {};
      _pendingEditRequests = {};
      _overallEditRequest = null;
      _hasExistingMarks = false;
      _editingExisting = false;
      _error = null;
      _message = null;
    });
    if (_testCode.text.trim().isNotEmpty) {
      await _loadStudents();
    }
  }

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  String _normalizeBoard(String value) {
    final normalized = value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (['state', 'stateboard', 's'].contains(normalized)) return 'stateboard';
    if (['isc', 'icse', 'i'].contains(normalized)) return 'isc';
    if (['cbse', 'c'].contains(normalized)) return 'cbse';
    return normalized;
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\\s+'), '');
    if (code.isEmpty) {
      setState(() { _error = 'Enter a test code to continue.'; _message = null; });
      return;
    }
    if (_classKey == null) {
      setState(() => _error = 'Select a board and class.');
      return;
    }
    if (_subject == null || _subject!.isEmpty) {
      setState(() => _error = 'Mathematics or Physics subject is not available.');
      return;
    }

    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    List<_RegularMarkStudent> loaded = [];
    try {
      // Student group comes only from the Regular Student roster filters.
      // It does not depend on test registration or previously entered marks.
      final rosterResponse = await _api.get('/students', queryParameters: {
        'class': _selectedClass,
        'board': _selectedBoard,
        'subject_id': int.parse(_subject!),
      });
      final roster = rosterResponse.data is List
          ? (rosterResponse.data as List).whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row)).toList()
          : <Map<String, dynamic>>[];
      loaded = roster
          .where((row) => matchesAcademicYearPrefix(
                (row['roll_no'] ?? '').toString(), _academicYear,
              ))
          .map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList();

      if (loaded.isEmpty) {
        throw Exception('No Regular Batch students found for the selected academic year, board, class and subject.');
      }

      // Test metadata (including maximum marks) is looked up separately by
      // test code. It does not determine which students appear in the group.
      final testsResponse = await _api.get('/tests');
      final tests = testsResponse.data is List
          ? (testsResponse.data as List).whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row)).toList()
          : <Map<String, dynamic>>[];
      Map<String, dynamic>? test;
      for (final row in tests) {
        if ((row['test_code'] ?? '').toString().trim().toUpperCase() == code) {
          test = row;
          break;
        }
      }
      if (test == null) {
        throw Exception('Test code not found. Check the test code and try again.');
      }
      final testDetails = test;

      // The selected Board/Class/Subject/Academic Year determine the roster.
      // Test code is used only to retrieve test metadata (including total marks).
      // Existing marks are optional metadata only. If no marks are stored yet,
      // the student roster still loads normally.
      try {
        final marksResponse = await _api.get(
          '/regular-mark-entry/${Uri.encodeComponent(code)}',
          queryParameters: {'facultyId': widget.facultyId},
        );
        final data = marksResponse.data;
        final marksRaw = data is Map ? data['marks'] : null;
        if (marksRaw is List) {
          final visibleRolls = loaded.map((student) => student.rollNo.trim().toUpperCase()).toSet();
          for (final row in marksRaw.whereType<Map>()) {
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            if (visibleRolls.contains(roll)) {
              final saved = Map<String, dynamic>.from(row);
              final student = loaded.firstWhere((item) => item.rollNo.trim().toUpperCase() == roll);
              student.marks.text = (saved['marks_obtained'] ?? '').toString();
              _markAuditByRoll[roll] = saved;
            }
          }
        }
      } catch (_) {
        // Marks are optional for displaying the selected student group.
        // A missing marks record or marks API issue must not hide the roster.
      }

      final savedDate = DateTime.tryParse((testDetails['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      _chapter.text = (testDetails['chapter'] ?? '').toString();
      _portions.text = (testDetails['portion'] ?? '').toString();

      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && _markAuditByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                !['Pending', 'Approved'].contains((row['status'] ?? '').toString()) ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (row['status'] == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (row['status'] == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded;
        _test = {
          ...testDetails,
          'test_code': code,
          'total_marks': testDetails['total_marks'],
          'board': testDetails['board'] ?? _selectedBoard,
          'class': testDetails['class'] ?? _selectedClass,
          'subject': testDetails['subject_name'] ?? _selectedSubjectName(),
          'subject_id': testDetails['subject_id'] ?? _subject,
        };
        _hasExistingMarks = _markAuditByRoll.isNotEmpty;
        _editingExisting = _markAuditByRoll.isEmpty;
        _approvedEditRequests = approved;
        _pendingEditRequests = pending;
        _overallEditRequest = overallEditRequest;
        _testCode.text = code;
      });
    } catch (error) {
      for (final student in loaded) { student.dispose(); }
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Marks missing'),
        content: Text('Enter marks for all students before saving:\\n\\n${missing.map((s) => '${s.name} (${s.rollNo})').join('\\n')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Return to marks')),
        ],
      ),
    ) ?? false;
  }

  Future<bool> _confirmAbsent(List<_RegularMarkStudent> absent) async {
    if (absent.isEmpty) return true;
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Absent students'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: absent.map((s) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('${s.name} — Roll No: ${s.rollNo}'),
            )).toList(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continue')),
        ],
      ),
    ) ?? false;
  }

  Future<bool> _confirmSubmit() async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submit marks'),
        content: const Text('Are you sure you want to submit these marks?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Submit')),
        ],
      ),
    ) ?? false;
  }

  Future<void> _saveMarks() async {
    if (_students.isEmpty || _test == null || _saving) return;
    if (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved') {
      await _saveOverallApprovedMarks();
      return;
    }
    final chapterValue = _chapter.text.trim();
    final isAdminMarksCorrection = _hasExistingMarks && _isAdmin && _editingExisting;
    // Existing test metadata is retained for marks-only corrections.
    if (!isAdminMarksCorrection) {
      if (!RegExp(r'^(?:[1-9]\d*|combined)$', caseSensitive: false).hasMatch(chapterValue)) {
        setState(() { _chapterError = 'Chapter must be a number or combined.'; _portionsError = null; _markErrorsByRoll.clear(); _error = null; });
        return;
      }
      if (_portions.text.trim().isEmpty) {
        setState(() { _chapterError = null; _portionsError = 'Enter the portions for this test.'; _markErrorsByRoll.clear(); _error = null; });
        return;
      }
    }
    setState(() { _chapterError = null; _portionsError = null; _markErrorsByRoll.clear(); _error = null; });
    final missing = _students.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = _students.where((s) {
      final value = s.marks.text.trim().toUpperCase();
      if (value == 'A') return false;
      final number = int.tryParse(value);
      return number == null || number < 0 || number > 100000;
    }).toList();
    if (invalid.isNotEmpty) {
      setState(() { for (final student in invalid) { _markErrorsByRoll[student.rollNo] = 'Enter a whole number or A.'; } });
      return;
    }

    final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
    if (maxMarks != null) {
      final overMax = _students.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = _students.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = _students.map((s) => {
        'roll_no': s.rollNo,
        'marks': s.marks.text.trim().toUpperCase(),
      }).toList();
      await _api.post('/regular-mark-entry/submit', data: {
        'facultyId': widget.facultyId,
        'testCode': _testCode.text.trim().toUpperCase(),
        'testDate': _testDateString,
        'chapter': chapterValue,
        'portion': _portions.text.trim(),
        'records': records,
      });
      if (!mounted) return;
      await _loadStudents();
      if (mounted) setState(() { _message = 'Marks saved successfully.'; _error = null; });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error, saving: true));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Color _markBandColor(double percentage) {
    if (percentage < 35) return const Color(0xFFFFDADA);
    if (percentage <= 60) return const Color(0xFFFFF1B8);
    return const Color(0xFFD9F2DF);
  }

  String _markBandLabel(double percentage) => percentage < 35 ? 'Low' : percentage <= 60 ? 'Medium' : 'High';

  double? _studentPercentage(_RegularMarkStudent student) {
    final obtained = double.tryParse(student.marks.text.trim());
    final maximum = double.tryParse((_test?['total_marks'] ?? '').toString());
    if (obtained == null || maximum == null || maximum <= 0) return null;
    return obtained / maximum * 100;
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    if (!_hasExistingMarks || _students.isEmpty || _test == null) return;
    String format = 'PDF';
    bool withColour = true;
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Export student report'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Format', style: TextStyle(fontWeight: FontWeight.w700)),
            RadioListTile<String>(contentPadding: EdgeInsets.zero, title: const Text('PDF'), value: 'PDF', groupValue: format, onChanged: (v) => setDialogState(() => format = v!)),
            RadioListTile<String>(contentPadding: EdgeInsets.zero, title: const Text('Image (PNG)'), value: 'PNG', groupValue: format, onChanged: (v) => setDialogState(() => format = v!)),
            const Divider(),
            const Text('Colour option', style: TextStyle(fontWeight: FontWeight.w700)),
            RadioListTile<bool>(contentPadding: EdgeInsets.zero, title: const Text('With Colour'), value: true, groupValue: withColour, onChanged: (v) => setDialogState(() => withColour = v!)),
            RadioListTile<bool>(contentPadding: EdgeInsets.zero, title: const Text('Without Colour'), value: false, groupValue: withColour, onChanged: (v) => setDialogState(() => withColour = v!)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Export')),
          ],
        ),
      ),
    );
    if (choice != true || !mounted) return;
    try {
      final className = (_test?['class'] ?? '-').toString();
      final subject = (_test?['subject'] ?? '-').toString();
      final portion = _portions.text.trim().isNotEmpty ? _portions.text.trim() : (_test?['portion'] ?? '-').toString();
      final chapter = _chapter.text.trim().isNotEmpty ? _chapter.text.trim() : (_test?['chapter'] ?? '').toString();
      final fullPortion = chapter.isEmpty || chapter == '-' ? portion : '$chapter - $portion';
      final maximum = (_test?['total_marks'] ?? '-').toString();
      final rows = _students.map((student) {
        final value = student.marks.text.trim().toUpperCase();
        final percentage = _studentPercentage(student);
        return <String, String>{
          'name': student.name, 'roll': student.rollNo, 'marks': value.isEmpty ? '-' : value,
          'percentage': percentage == null ? '-' : '${percentage.toStringAsFixed(1)}%',
          'band': percentage == null ? '-' : _markBandLabel(percentage),
          'colour': percentage == null ? '' : (percentage < 35 ? 'red' : percentage <= 60 ? 'yellow' : 'green'),
        };
      }).toList();
      if (format == 'PDF') {
        final document = pw.Document();
        document.addPage(pw.MultiPage(
          pageFormat: pdf.PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(30, 34, 30, 34),
          build: (context) => [
            pw.Text(
              'INTELLEKT Student Marks Report',
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: pdf.PdfColors.black),
            ),
            pw.SizedBox(height: 16),
            pw.Container(
              width: 290,
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: pdf.PdfColors.white,
                border: pw.Border.all(color: pdf.PdfColors.grey600, width: 0.8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Class: $className', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
                  pw.Text('Subject: $subject', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
                  pw.Text('Portion: $fullPortion', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
                  pw.Text('Date: ${_reportDate()}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
                  pw.Text('Maximum marks: $maximum', style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Table(
              border: pw.TableBorder.all(color: pdf.PdfColors.grey800, width: 0.7),
              columnWidths: {
                0: const pw.FlexColumnWidth(2.2),
                1: const pw.FlexColumnWidth(1.5),
                2: const pw.FlexColumnWidth(1.2),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: pdf.PdfColors.indigo),
                  children: ['Student', 'Roll No', 'Marks'].map((heading) => pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    child: pw.Text(heading, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: pdf.PdfColors.white)),
                  )).toList(),
                ),
                ...rows.map((row) {
                  final band = row['colour'];
                  final fill = !withColour
                      ? pdf.PdfColors.white
                      : band == 'red'
                          ? pdf.PdfColors.red100
                          : band == 'yellow'
                              ? pdf.PdfColors.yellow100
                              : band == 'green'
                                  ? pdf.PdfColors.green100
                                  : pdf.PdfColors.white;
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(color: fill),
                    children: [row['name']!, row['roll']!, row['marks']!].map((value) => pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: pw.Text(value, style: const pw.TextStyle(fontSize: 9)),
                    )).toList(),
                  );
                }),
              ],
            ),
          ],
        ));
        final bytes = await document.save();
        final savedPath = await FilePicker.platform.saveFile(
          dialogTitle: 'Save marks report',
          fileName: 'marks_${_testCode.text.trim().toUpperCase()}.pdf',
          type: FileType.custom,
          allowedExtensions: ['pdf'],
          bytes: Uint8List.fromList(bytes),
        );
        if (savedPath == null) {
          if (mounted) setState(() => _message = 'PDF export was cancelled. No file was saved.');
          return;
        }
      } else {
        const double width = 1200, margin = 48, headerHeight = 310, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Class: $className', margin, 112, 23); drawText('Subject: $subject', margin, 150, 23);
        drawText('Portion: $fullPortion', margin, 188, 23); drawText('Date: ${_reportDate()}', margin, 226, 23);
        drawText('Maximum marks: $maximum', margin, 264, 23);
        final tableTop = headerHeight;
        final xs = [margin, 520.0, 820.0];
        drawText('Student', xs[0], tableTop, 21, bold: true); drawText('Roll No', xs[1], tableTop, 21, bold: true);
        drawText('Marks', xs[2], tableTop, 21, bold: true);
        canvas.drawLine(Offset(margin, tableTop + 42), Offset(width - margin, tableTop + 42), Paint()..color = const Color(0xFF777777)..strokeWidth = 2);
        for (var i = 0; i < rows.length; i++) {
          final row = rows[i], top = tableTop + 48 + i * rowHeight;
          if (withColour) {
            final band = row['colour'];
            final fill = band == 'red' ? const Color(0xFFFFDADA) : band == 'yellow' ? const Color(0xFFFFF1B8) : band == 'green' ? const Color(0xFFD9F2DF) : const Color(0xFFFFFFFF);
            canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(margin - 8, top, width - margin * 2 + 16, rowHeight - 6), const Radius.circular(8)), Paint()..color = fill);
          }
          drawText(row['name']!, xs[0], top + 18, 20); drawText(row['roll']!, xs[1], top + 18, 20);
          drawText(row['marks']!, xs[2], top + 18, 20);
        }
        final picture = recorder.endRecording();
        final image = await picture.toImage(width.toInt(), height.toInt());
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose(); picture.dispose();
        if (byteData == null) throw Exception('Could not create PNG image.');
        final bytes = byteData.buffer.asUint8List();
        final savedPath = await FilePicker.platform.saveFile(dialogTitle: 'Save marks report', fileName: 'marks_${_testCode.text.trim().toUpperCase()}.png', type: FileType.custom, allowedExtensions: ['png'], bytes: Uint8List.fromList(bytes));
        if (savedPath == null) {
          if (mounted) setState(() => _message = 'PNG export was cancelled. No file was saved.');
          return;
        }
      }
      if (mounted) setState(() { _message = '$format report saved successfully.'; _error = null; });
    } catch (error) {
      if (mounted) setState(() {
        _message = null;
        _error = 'Could not export report: $error';
      });
    }
  }
  Widget _notice(String text, {required bool error}) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: error ? Colors.red.shade50 : Colors.green.shade50,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: error ? Colors.red.shade200 : Colors.green.shade200),
    ),
    child: Text(text, style: TextStyle(color: error ? Colors.red.shade800 : Colors.green.shade800)),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Select student group', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _classKey,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Board and Class', border: OutlineInputBorder()),
                  items: _classes.map((row) {
                    final board = (row['board'] ?? '').toString();
                    final cls = (row['class'] ?? row['class_name'] ?? '').toString();
                    return DropdownMenuItem(value: '$board||$cls', child: Text('$board - $cls'));
                  }).toList(),
                  onChanged: _loading || _saving ? null : (value) {
                    setState(() {
                      _classKey = value;
                      _students = [];
                      _test = null;
                      _error = null;
                      _message = null;
                    });
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: _subject,
                  decoration: const InputDecoration(labelText: 'Subject', border: OutlineInputBorder()),
                  items: _subjects.map((row) => DropdownMenuItem<String>(
                    value: (row['subject_id'] ?? '').toString(),
                    child: Text((row['subject_name'] ?? '').toString()),
                  )).toList(),
                  onChanged: _loading || _saving ? null : (value) {
                    setState(() {
                      _subject = value;
                      _students = [];
                      _test = null;
                      _error = null;
                      _message = null;
                    });
                  },
                ),
                const SizedBox(height: 8),
                AcademicYearPrefixFilter(
                  selectedYear: _academicYear,
                  onChanged: _loading || _saving ? null : _changeAcademicYear,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(onPressed: _loading ? null : _pickTestDate, icon: const Icon(Icons.calendar_month_outlined), label: Text('Test date: $_testDateString')),
                const SizedBox(height: 8),
                TextField(
                  controller: _testCode,
                  readOnly: _students.isNotEmpty,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _loadStudents(),
                  decoration: const InputDecoration(
                    labelText: 'Test code',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                if (_students.isEmpty)
                  ElevatedButton(
                    onPressed: _loading ? null : _loadStudents,
                    child: _loading ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Load students'),
                  )
                else
                  OutlinedButton(
                    onPressed: _saving ? null : _changeTestCode,
                    child: const Text('Change test code'),
                  ),
              ]),
            ),
          ),
          if (_test != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    Text('Board: ${_test?['board'] ?? '-'}'),
                    Text('Class: ${_test?['class'] ?? '-'}'),
                    Text('Subject: ${_test?['subject'] ?? '-'}'),
                    Text('Maximum marks: ${_test?['total_marks'] ?? '-'}'),
                  ],
                ),
              ),
            ),
            if (_hasExistingMarks && !_isAdmin) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('Overall test edit access', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
                    const SizedBox(height: 8),
                    if (_overallEditRequest?['status'] == 'Pending') ...[
                      const Text('Overall edit request is pending admin approval.'),
                      TextButton.icon(
                        onPressed: _loading ? null : _loadStudents,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Refresh approval status'),
                      ),
                    ] else if (_overallEditRequest?['status'] == 'Approved') ...[
                      const Text('Overall edit access approved. You can edit marks for all students below.'),
                      TextButton.icon(
                        onPressed: _loading ? null : _loadStudents,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Refresh marks and approval'),
                      ),
                    ] else
                      OutlinedButton.icon(
                        onPressed: (_saving || _loading) ? null : _requestOverallMarkEdit,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Request Edit Access for Entire Test'),
                      ),
                  ]),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _chapter,
              onChanged: (_) { if (_chapterError != null) setState(() => _chapterError = null); },
              decoration: InputDecoration(
                labelText: 'Chapter',
                hintText: 'Enter chapter number or combined',
                border: const OutlineInputBorder(),
                errorText: _chapterError,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _portions,
              onChanged: (_) { if (_portionsError != null) setState(() => _portionsError = null); },
              decoration: InputDecoration(
                labelText: 'Portions',
                hintText: 'Enter portions covered in this test',
                border: const OutlineInputBorder(),
                errorText: _portionsError,
              ),
            ),
            if (_hasExistingMarks && _isAdmin)
              Align(alignment: Alignment.centerRight, child: TextButton.icon(
                onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
              )),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            ..._students.map((student) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(student.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(student.rollNo, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  ])),
                  if (_hasExistingMarks && !_isAdmin && !['Pending', 'Approved'].contains((_overallEditRequest?['status'] ?? '').toString()))
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      if (_pendingEditRequests.containsKey(student.rollNo.trim().toUpperCase()))
                        const Text('Request Pending', style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
                      else if (_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()))
                        TextButton(onPressed: _saving ? null : () => _applyApprovedMarkEdit(student), child: const Text('Save Approved Edit'))
                      else
                        TextButton(onPressed: _saving ? null : () => _requestMarkEdit(student), child: const Text('Request Edit')),
                    ]),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: student.marks,
                      onChanged: (_) { if (_markErrorsByRoll.containsKey(student.rollNo)) setState(() => _markErrorsByRoll.remove(student.rollNo)); },
                      enabled: !_hasExistingMarks || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _hasExistingMarks && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                      ),
                    ),
                  ),
                  ]),
                  if (_markAuditByRoll[student.rollNo.trim().toUpperCase()] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Entered/updated by: ' +
                        (_markAuditByRoll[student.rollNo.trim().toUpperCase()]!['updated_by_name'] ?? _markAuditByRoll[student.rollNo.trim().toUpperCase()]!['entered_by_name'] ?? '-').toString() +
                        '  •  Date: ' +
                        (DateTime.tryParse((_markAuditByRoll[student.rollNo.trim().toUpperCase()]!['updated_at'] ?? _markAuditByRoll[student.rollNo.trim().toUpperCase()]!['entered_at'] ?? '').toString())?.toLocal().toString().split('.').first ?? '-'),
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                ]),
              ),
            )),
            const SizedBox(height: 8),
            if (!_hasExistingMarks || (_isAdmin && _editingExisting) || (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin ? 'Save All Approved Edits' : (_hasExistingMarks ? 'Save Changes' : 'Save Marks'))),
            if (_hasExistingMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
          ],
        ],
      ),
    );
  }
}
