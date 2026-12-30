import 'package:intellekt_mobile/core/ui/motion.dart';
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
  final TextEditingController _studentSearch = TextEditingController();
  final FocusNode _studentSearchFocus = FocusNode();
  String _academicYear = '';
  String _studentQuery = '';
  List<String> get _availableAcademicYears {
    final years = <String>{};
    for (final student in _students) {
      final roll = student.rollNo.trim().toUpperCase();
      if (roll.startsWith('IA')) {
        years.add('2026-2027');
      } else if (roll.length >= 2) {
        final start = int.tryParse(roll.substring(0, 2));
        if (start != null) {
          final startYear = 2000 + start;
          years.add('$startYear-${startYear + 1}');
        }
      }
    }
    final result = years.toList()..sort();
    return result;
  }
  List<_RegularMarkStudent> get _visibleStudents => _students.where((student) {
    final matchesYear = matchesAcademicYearPrefix(student.rollNo, _academicYear);
    final query = _studentQuery.trim().toLowerCase();
    final matchesSearch = query.isEmpty || student.name.toLowerCase().contains(query) || student.rollNo.toLowerCase().contains(query);
    return matchesYear && matchesSearch;
  }).toList();
  List<_RegularMarkStudent> _students = [];
  Map<String, dynamic>? _test;
  DateTime _testDate = DateTime.now();
  bool _hasExistingMarks = false, _editingExisting = false;
  bool get _visibleHasSavedMarks => _visibleStudents.any((student) => _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()));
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

  String? _markValidationError(String rawValue) {
    final value = rawValue.trim().toUpperCase();
    if (value.isEmpty || value == 'A') return null;
    if (!RegExp(r'^\d+
  @override
  void dispose() {
    _testCode.dispose();
    _chapter.dispose();
    _portions.dispose();
    _studentSearch.dispose();
    _studentSearchFocus.dispose();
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
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(context: context, initialDate: _testDate, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _testDate = picked);
  }

  Future<void> _requestMarkEdit(_RegularMarkStudent student) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
        if (!RegExp(r'^\d+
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

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _studentSearch.clear(); _studentQuery = ''; _academicYear = ''; _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      const validationMessage = 'Enter a test code to continue.';
      setState(() { _error = validationMessage; _message = null; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text(validationMessage),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    try {
      final response = await _api.get(
        '/regular-mark-entry/${Uri.encodeComponent(code)}',
        queryParameters: {'facultyId': widget.facultyId},
      );
      final data = response.data;
      final test = data is Map && data['test'] is Map
          ? Map<String, dynamic>.from(data['test'] as Map)
          : <String, dynamic>{};
      final raw = data is Map ? data['students'] : null;
      final loaded = raw is List
          ? raw.whereType<Map>().map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList()
          : <_RegularMarkStudent>[];
      final marksRaw = data is Map ? data['marks'] : null;
      final marksByRoll = <String, Map<String, dynamic>>{};
      if (marksRaw is List) {
        for (final row in marksRaw.whereType<Map>()) {
          marksByRoll[(row['roll_no'] ?? '').toString().trim().toUpperCase()] = Map<String, dynamic>.from(row);
        }
      }
      for (final student in loaded) {
        final saved = marksByRoll[student.rollNo.trim().toUpperCase()];
        if (saved != null) {
          student.marks.text = (saved['marks_obtained'] ?? '').toString();
          _markAuditByRoll[student.rollNo.trim().toUpperCase()] = saved;
        }
      }
      final savedDate = DateTime.tryParse((test['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      // Preserve existing test metadata so an admin can correct marks only.
      _chapter.text = (test['chapter'] ?? '').toString();
      _portions.text = (test['portion'] ?? '').toString();
      if (loaded.isEmpty) throw DioException(
        requestOptions: RequestOptions(path: '/regular-mark-entry'),
        response: Response(
          requestOptions: RequestOptions(path: '/regular-mark-entry'),
          statusCode: 404,
          data: {'error': 'No students'},
        ),
      );
      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && marksByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            final status = (row['status'] ?? '').toString();
            if (status == 'Applied') {
              final appliedAt = row['applied_at'];
              if (appliedAt != null) {
                final targets = roll == '*'
                    ? loaded.map((student) => student.rollNo.trim().toUpperCase())
                    : [roll];
                for (final targetRoll in targets) {
                  final audit = _markAuditByRoll[targetRoll];
                  if (audit != null) {
                    final previous = DateTime.tryParse((audit['updated_at'] ?? audit['entered_at'] ?? '').toString());
                    final applied = DateTime.tryParse(appliedAt.toString());
                    if (applied != null && (previous == null || applied.isAfter(previous))) {
                      audit['updated_at'] = appliedAt;
                      audit['updated_by_name'] = row['requested_by_name'] ?? widget.facultyId;
                    }
                  }
                }
              }
              continue;
            }
            if (!['Pending', 'Approved'].contains(status)) continue;
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (status == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (status == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded; _test = test; _hasExistingMarks = marksByRoll.isNotEmpty;
        _editingExisting = marksByRoll.isEmpty; _approvedEditRequests = approved;
        _pendingEditRequests = pending; _overallEditRequest = overallEditRequest; _testCode.text = code;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    // Save only the students currently shown by the search and academic-year filters.
    // Students hidden by the filters are not included in this submission.
    final studentsToSave = _visibleStudents;
    if (studentsToSave.isEmpty) {
      setState(() => _message = 'No students are selected to save.');
      return;
    }
    final missing = studentsToSave.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = studentsToSave.where((s) {
      final value = s.marks.text.trim().toUpperCase();
      if (value == 'A') return false;
      final number = int.tryParse(value);
      return !RegExp(r'^\d+
    }).toList();
    if (invalid.isNotEmpty) {
      setState(() { for (final student in invalid) { _markErrorsByRoll[student.rollNo] = 'Enter a whole number or A.'; } });
      return;
    }

    final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
    if (maxMarks != null) {
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      onChanged: (value) {
                        final validationError = _markValidationError(value);
                        setState(() {
                          if (validationError == null) {
                            _markErrorsByRoll.remove(student.rollNo);
                          } else {
                            _markErrorsByRoll[student.rollNo] = validationError;
                          }
                        });
                      },
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
).hasMatch(value)) return 'Enter a whole number or A.';
    final number = int.tryParse(value);
    if (number == null || number > 100000) return 'Marks must be between 0 and 100000.';
    final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
    if (maxMarks != null && number > maxMarks) return 'Cannot exceed $maxMarks.';
    return null;
  }

  @override
  void dispose() {
    _testCode.dispose();
    _chapter.dispose();
    _portions.dispose();
    _studentSearch.dispose();
    _studentSearchFocus.dispose();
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
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(context: context, initialDate: _testDate, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _testDate = picked);
  }

  Future<void> _requestMarkEdit(_RegularMarkStudent student) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _studentSearch.clear(); _studentQuery = ''; _academicYear = ''; _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      const validationMessage = 'Enter a test code to continue.';
      setState(() { _error = validationMessage; _message = null; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text(validationMessage),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    try {
      final response = await _api.get(
        '/regular-mark-entry/${Uri.encodeComponent(code)}',
        queryParameters: {'facultyId': widget.facultyId},
      );
      final data = response.data;
      final test = data is Map && data['test'] is Map
          ? Map<String, dynamic>.from(data['test'] as Map)
          : <String, dynamic>{};
      final raw = data is Map ? data['students'] : null;
      final loaded = raw is List
          ? raw.whereType<Map>().map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList()
          : <_RegularMarkStudent>[];
      final marksRaw = data is Map ? data['marks'] : null;
      final marksByRoll = <String, Map<String, dynamic>>{};
      if (marksRaw is List) {
        for (final row in marksRaw.whereType<Map>()) {
          marksByRoll[(row['roll_no'] ?? '').toString().trim().toUpperCase()] = Map<String, dynamic>.from(row);
        }
      }
      for (final student in loaded) {
        final saved = marksByRoll[student.rollNo.trim().toUpperCase()];
        if (saved != null) {
          student.marks.text = (saved['marks_obtained'] ?? '').toString();
          _markAuditByRoll[student.rollNo.trim().toUpperCase()] = saved;
        }
      }
      final savedDate = DateTime.tryParse((test['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      // Preserve existing test metadata so an admin can correct marks only.
      _chapter.text = (test['chapter'] ?? '').toString();
      _portions.text = (test['portion'] ?? '').toString();
      if (loaded.isEmpty) throw DioException(
        requestOptions: RequestOptions(path: '/regular-mark-entry'),
        response: Response(
          requestOptions: RequestOptions(path: '/regular-mark-entry'),
          statusCode: 404,
          data: {'error': 'No students'},
        ),
      );
      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && marksByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            final status = (row['status'] ?? '').toString();
            if (status == 'Applied') {
              final appliedAt = row['applied_at'];
              if (appliedAt != null) {
                final targets = roll == '*'
                    ? loaded.map((student) => student.rollNo.trim().toUpperCase())
                    : [roll];
                for (final targetRoll in targets) {
                  final audit = _markAuditByRoll[targetRoll];
                  if (audit != null) {
                    final previous = DateTime.tryParse((audit['updated_at'] ?? audit['entered_at'] ?? '').toString());
                    final applied = DateTime.tryParse(appliedAt.toString());
                    if (applied != null && (previous == null || applied.isAfter(previous))) {
                      audit['updated_at'] = appliedAt;
                      audit['updated_by_name'] = row['requested_by_name'] ?? widget.facultyId;
                    }
                  }
                }
              }
              continue;
            }
            if (!['Pending', 'Approved'].contains(status)) continue;
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (status == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (status == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded; _test = test; _hasExistingMarks = marksByRoll.isNotEmpty;
        _editingExisting = marksByRoll.isEmpty; _approvedEditRequests = approved;
        _pendingEditRequests = pending; _overallEditRequest = overallEditRequest; _testCode.text = code;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    // Save only the students currently shown by the search and academic-year filters.
    // Students hidden by the filters are not included in this submission.
    final studentsToSave = _visibleStudents;
    if (studentsToSave.isEmpty) {
      setState(() => _message = 'No students are selected to save.');
      return;
    }
    final missing = studentsToSave.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = studentsToSave.where((s) {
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
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
).hasMatch(newValue) || number == null || number < 0 || (maxMarks != null && number > maxMarks)) {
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

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _studentSearch.clear(); _studentQuery = ''; _academicYear = ''; _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      const validationMessage = 'Enter a test code to continue.';
      setState(() { _error = validationMessage; _message = null; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text(validationMessage),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    try {
      final response = await _api.get(
        '/regular-mark-entry/${Uri.encodeComponent(code)}',
        queryParameters: {'facultyId': widget.facultyId},
      );
      final data = response.data;
      final test = data is Map && data['test'] is Map
          ? Map<String, dynamic>.from(data['test'] as Map)
          : <String, dynamic>{};
      final raw = data is Map ? data['students'] : null;
      final loaded = raw is List
          ? raw.whereType<Map>().map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList()
          : <_RegularMarkStudent>[];
      final marksRaw = data is Map ? data['marks'] : null;
      final marksByRoll = <String, Map<String, dynamic>>{};
      if (marksRaw is List) {
        for (final row in marksRaw.whereType<Map>()) {
          marksByRoll[(row['roll_no'] ?? '').toString().trim().toUpperCase()] = Map<String, dynamic>.from(row);
        }
      }
      for (final student in loaded) {
        final saved = marksByRoll[student.rollNo.trim().toUpperCase()];
        if (saved != null) {
          student.marks.text = (saved['marks_obtained'] ?? '').toString();
          _markAuditByRoll[student.rollNo.trim().toUpperCase()] = saved;
        }
      }
      final savedDate = DateTime.tryParse((test['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      // Preserve existing test metadata so an admin can correct marks only.
      _chapter.text = (test['chapter'] ?? '').toString();
      _portions.text = (test['portion'] ?? '').toString();
      if (loaded.isEmpty) throw DioException(
        requestOptions: RequestOptions(path: '/regular-mark-entry'),
        response: Response(
          requestOptions: RequestOptions(path: '/regular-mark-entry'),
          statusCode: 404,
          data: {'error': 'No students'},
        ),
      );
      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && marksByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            final status = (row['status'] ?? '').toString();
            if (status == 'Applied') {
              final appliedAt = row['applied_at'];
              if (appliedAt != null) {
                final targets = roll == '*'
                    ? loaded.map((student) => student.rollNo.trim().toUpperCase())
                    : [roll];
                for (final targetRoll in targets) {
                  final audit = _markAuditByRoll[targetRoll];
                  if (audit != null) {
                    final previous = DateTime.tryParse((audit['updated_at'] ?? audit['entered_at'] ?? '').toString());
                    final applied = DateTime.tryParse(appliedAt.toString());
                    if (applied != null && (previous == null || applied.isAfter(previous))) {
                      audit['updated_at'] = appliedAt;
                      audit['updated_by_name'] = row['requested_by_name'] ?? widget.facultyId;
                    }
                  }
                }
              }
              continue;
            }
            if (!['Pending', 'Approved'].contains(status)) continue;
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (status == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (status == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded; _test = test; _hasExistingMarks = marksByRoll.isNotEmpty;
        _editingExisting = marksByRoll.isEmpty; _approvedEditRequests = approved;
        _pendingEditRequests = pending; _overallEditRequest = overallEditRequest; _testCode.text = code;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    // Save only the students currently shown by the search and academic-year filters.
    // Students hidden by the filters are not included in this submission.
    final studentsToSave = _visibleStudents;
    if (studentsToSave.isEmpty) {
      setState(() => _message = 'No students are selected to save.');
      return;
    }
    final missing = studentsToSave.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = studentsToSave.where((s) {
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
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
).hasMatch(value)) return 'Enter a whole number or A.';
    final number = int.tryParse(value);
    if (number == null || number > 100000) return 'Marks must be between 0 and 100000.';
    final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
    if (maxMarks != null && number > maxMarks) return 'Cannot exceed $maxMarks.';
    return null;
  }

  @override
  void dispose() {
    _testCode.dispose();
    _chapter.dispose();
    _portions.dispose();
    _studentSearch.dispose();
    _studentSearchFocus.dispose();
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
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(context: context, initialDate: _testDate, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _testDate = picked);
  }

  Future<void> _requestMarkEdit(_RegularMarkStudent student) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _studentSearch.clear(); _studentQuery = ''; _academicYear = ''; _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      const validationMessage = 'Enter a test code to continue.';
      setState(() { _error = validationMessage; _message = null; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text(validationMessage),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    try {
      final response = await _api.get(
        '/regular-mark-entry/${Uri.encodeComponent(code)}',
        queryParameters: {'facultyId': widget.facultyId},
      );
      final data = response.data;
      final test = data is Map && data['test'] is Map
          ? Map<String, dynamic>.from(data['test'] as Map)
          : <String, dynamic>{};
      final raw = data is Map ? data['students'] : null;
      final loaded = raw is List
          ? raw.whereType<Map>().map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList()
          : <_RegularMarkStudent>[];
      final marksRaw = data is Map ? data['marks'] : null;
      final marksByRoll = <String, Map<String, dynamic>>{};
      if (marksRaw is List) {
        for (final row in marksRaw.whereType<Map>()) {
          marksByRoll[(row['roll_no'] ?? '').toString().trim().toUpperCase()] = Map<String, dynamic>.from(row);
        }
      }
      for (final student in loaded) {
        final saved = marksByRoll[student.rollNo.trim().toUpperCase()];
        if (saved != null) {
          student.marks.text = (saved['marks_obtained'] ?? '').toString();
          _markAuditByRoll[student.rollNo.trim().toUpperCase()] = saved;
        }
      }
      final savedDate = DateTime.tryParse((test['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      // Preserve existing test metadata so an admin can correct marks only.
      _chapter.text = (test['chapter'] ?? '').toString();
      _portions.text = (test['portion'] ?? '').toString();
      if (loaded.isEmpty) throw DioException(
        requestOptions: RequestOptions(path: '/regular-mark-entry'),
        response: Response(
          requestOptions: RequestOptions(path: '/regular-mark-entry'),
          statusCode: 404,
          data: {'error': 'No students'},
        ),
      );
      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && marksByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            final status = (row['status'] ?? '').toString();
            if (status == 'Applied') {
              final appliedAt = row['applied_at'];
              if (appliedAt != null) {
                final targets = roll == '*'
                    ? loaded.map((student) => student.rollNo.trim().toUpperCase())
                    : [roll];
                for (final targetRoll in targets) {
                  final audit = _markAuditByRoll[targetRoll];
                  if (audit != null) {
                    final previous = DateTime.tryParse((audit['updated_at'] ?? audit['entered_at'] ?? '').toString());
                    final applied = DateTime.tryParse(appliedAt.toString());
                    if (applied != null && (previous == null || applied.isAfter(previous))) {
                      audit['updated_at'] = appliedAt;
                      audit['updated_by_name'] = row['requested_by_name'] ?? widget.facultyId;
                    }
                  }
                }
              }
              continue;
            }
            if (!['Pending', 'Approved'].contains(status)) continue;
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (status == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (status == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded; _test = test; _hasExistingMarks = marksByRoll.isNotEmpty;
        _editingExisting = marksByRoll.isEmpty; _approvedEditRequests = approved;
        _pendingEditRequests = pending; _overallEditRequest = overallEditRequest; _testCode.text = code;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    // Save only the students currently shown by the search and academic-year filters.
    // Students hidden by the filters are not included in this submission.
    final studentsToSave = _visibleStudents;
    if (studentsToSave.isEmpty) {
      setState(() => _message = 'No students are selected to save.');
      return;
    }
    final missing = studentsToSave.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = studentsToSave.where((s) {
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
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
).hasMatch(value) || number == null || number < 0 || number > 100000;
    }).toList();
    if (invalid.isNotEmpty) {
      setState(() { for (final student in invalid) { _markErrorsByRoll[student.rollNo] = 'Enter a whole number or A.'; } });
      return;
    }

    final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
    if (maxMarks != null) {
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
).hasMatch(value)) return 'Enter a whole number or A.';
    final number = int.tryParse(value);
    if (number == null || number > 100000) return 'Marks must be between 0 and 100000.';
    final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
    if (maxMarks != null && number > maxMarks) return 'Cannot exceed $maxMarks.';
    return null;
  }

  @override
  void dispose() {
    _testCode.dispose();
    _chapter.dispose();
    _portions.dispose();
    _studentSearch.dispose();
    _studentSearchFocus.dispose();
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
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(context: context, initialDate: _testDate, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _testDate = picked);
  }

  Future<void> _requestMarkEdit(_RegularMarkStudent student) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _studentSearch.clear(); _studentQuery = ''; _academicYear = ''; _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      const validationMessage = 'Enter a test code to continue.';
      setState(() { _error = validationMessage; _message = null; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text(validationMessage),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    try {
      final response = await _api.get(
        '/regular-mark-entry/${Uri.encodeComponent(code)}',
        queryParameters: {'facultyId': widget.facultyId},
      );
      final data = response.data;
      final test = data is Map && data['test'] is Map
          ? Map<String, dynamic>.from(data['test'] as Map)
          : <String, dynamic>{};
      final raw = data is Map ? data['students'] : null;
      final loaded = raw is List
          ? raw.whereType<Map>().map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList()
          : <_RegularMarkStudent>[];
      final marksRaw = data is Map ? data['marks'] : null;
      final marksByRoll = <String, Map<String, dynamic>>{};
      if (marksRaw is List) {
        for (final row in marksRaw.whereType<Map>()) {
          marksByRoll[(row['roll_no'] ?? '').toString().trim().toUpperCase()] = Map<String, dynamic>.from(row);
        }
      }
      for (final student in loaded) {
        final saved = marksByRoll[student.rollNo.trim().toUpperCase()];
        if (saved != null) {
          student.marks.text = (saved['marks_obtained'] ?? '').toString();
          _markAuditByRoll[student.rollNo.trim().toUpperCase()] = saved;
        }
      }
      final savedDate = DateTime.tryParse((test['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      // Preserve existing test metadata so an admin can correct marks only.
      _chapter.text = (test['chapter'] ?? '').toString();
      _portions.text = (test['portion'] ?? '').toString();
      if (loaded.isEmpty) throw DioException(
        requestOptions: RequestOptions(path: '/regular-mark-entry'),
        response: Response(
          requestOptions: RequestOptions(path: '/regular-mark-entry'),
          statusCode: 404,
          data: {'error': 'No students'},
        ),
      );
      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && marksByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            final status = (row['status'] ?? '').toString();
            if (status == 'Applied') {
              final appliedAt = row['applied_at'];
              if (appliedAt != null) {
                final targets = roll == '*'
                    ? loaded.map((student) => student.rollNo.trim().toUpperCase())
                    : [roll];
                for (final targetRoll in targets) {
                  final audit = _markAuditByRoll[targetRoll];
                  if (audit != null) {
                    final previous = DateTime.tryParse((audit['updated_at'] ?? audit['entered_at'] ?? '').toString());
                    final applied = DateTime.tryParse(appliedAt.toString());
                    if (applied != null && (previous == null || applied.isAfter(previous))) {
                      audit['updated_at'] = appliedAt;
                      audit['updated_by_name'] = row['requested_by_name'] ?? widget.facultyId;
                    }
                  }
                }
              }
              continue;
            }
            if (!['Pending', 'Approved'].contains(status)) continue;
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (status == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (status == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded; _test = test; _hasExistingMarks = marksByRoll.isNotEmpty;
        _editingExisting = marksByRoll.isEmpty; _approvedEditRequests = approved;
        _pendingEditRequests = pending; _overallEditRequest = overallEditRequest; _testCode.text = code;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    // Save only the students currently shown by the search and academic-year filters.
    // Students hidden by the filters are not included in this submission.
    final studentsToSave = _visibleStudents;
    if (studentsToSave.isEmpty) {
      setState(() => _message = 'No students are selected to save.');
      return;
    }
    final missing = studentsToSave.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = studentsToSave.where((s) {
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
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
).hasMatch(newValue) || number == null || number < 0 || (maxMarks != null && number > maxMarks)) {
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

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _studentSearch.clear(); _studentQuery = ''; _academicYear = ''; _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      const validationMessage = 'Enter a test code to continue.';
      setState(() { _error = validationMessage; _message = null; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text(validationMessage),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    try {
      final response = await _api.get(
        '/regular-mark-entry/${Uri.encodeComponent(code)}',
        queryParameters: {'facultyId': widget.facultyId},
      );
      final data = response.data;
      final test = data is Map && data['test'] is Map
          ? Map<String, dynamic>.from(data['test'] as Map)
          : <String, dynamic>{};
      final raw = data is Map ? data['students'] : null;
      final loaded = raw is List
          ? raw.whereType<Map>().map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList()
          : <_RegularMarkStudent>[];
      final marksRaw = data is Map ? data['marks'] : null;
      final marksByRoll = <String, Map<String, dynamic>>{};
      if (marksRaw is List) {
        for (final row in marksRaw.whereType<Map>()) {
          marksByRoll[(row['roll_no'] ?? '').toString().trim().toUpperCase()] = Map<String, dynamic>.from(row);
        }
      }
      for (final student in loaded) {
        final saved = marksByRoll[student.rollNo.trim().toUpperCase()];
        if (saved != null) {
          student.marks.text = (saved['marks_obtained'] ?? '').toString();
          _markAuditByRoll[student.rollNo.trim().toUpperCase()] = saved;
        }
      }
      final savedDate = DateTime.tryParse((test['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      // Preserve existing test metadata so an admin can correct marks only.
      _chapter.text = (test['chapter'] ?? '').toString();
      _portions.text = (test['portion'] ?? '').toString();
      if (loaded.isEmpty) throw DioException(
        requestOptions: RequestOptions(path: '/regular-mark-entry'),
        response: Response(
          requestOptions: RequestOptions(path: '/regular-mark-entry'),
          statusCode: 404,
          data: {'error': 'No students'},
        ),
      );
      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && marksByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            final status = (row['status'] ?? '').toString();
            if (status == 'Applied') {
              final appliedAt = row['applied_at'];
              if (appliedAt != null) {
                final targets = roll == '*'
                    ? loaded.map((student) => student.rollNo.trim().toUpperCase())
                    : [roll];
                for (final targetRoll in targets) {
                  final audit = _markAuditByRoll[targetRoll];
                  if (audit != null) {
                    final previous = DateTime.tryParse((audit['updated_at'] ?? audit['entered_at'] ?? '').toString());
                    final applied = DateTime.tryParse(appliedAt.toString());
                    if (applied != null && (previous == null || applied.isAfter(previous))) {
                      audit['updated_at'] = appliedAt;
                      audit['updated_by_name'] = row['requested_by_name'] ?? widget.facultyId;
                    }
                  }
                }
              }
              continue;
            }
            if (!['Pending', 'Approved'].contains(status)) continue;
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (status == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (status == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded; _test = test; _hasExistingMarks = marksByRoll.isNotEmpty;
        _editingExisting = marksByRoll.isEmpty; _approvedEditRequests = approved;
        _pendingEditRequests = pending; _overallEditRequest = overallEditRequest; _testCode.text = code;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    // Save only the students currently shown by the search and academic-year filters.
    // Students hidden by the filters are not included in this submission.
    final studentsToSave = _visibleStudents;
    if (studentsToSave.isEmpty) {
      setState(() => _message = 'No students are selected to save.');
      return;
    }
    final missing = studentsToSave.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = studentsToSave.where((s) {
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
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
).hasMatch(value)) return 'Enter a whole number or A.';
    final number = int.tryParse(value);
    if (number == null || number > 100000) return 'Marks must be between 0 and 100000.';
    final maxMarks = int.tryParse((_test?['total_marks'] ?? '').toString());
    if (maxMarks != null && number > maxMarks) return 'Cannot exceed $maxMarks.';
    return null;
  }

  @override
  void dispose() {
    _testCode.dispose();
    _chapter.dispose();
    _portions.dispose();
    _studentSearch.dispose();
    _studentSearchFocus.dispose();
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
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(context: context, initialDate: _testDate, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _testDate = picked);
  }

  Future<void> _requestMarkEdit(_RegularMarkStudent student) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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

  void _changeTestCode() {
    for (final student in _students) { student.dispose(); }
    setState(() { _students = []; _test = null; _chapter.clear(); _portions.clear(); _studentSearch.clear(); _studentQuery = ''; _academicYear = ''; _hasExistingMarks = false; _editingExisting = false; _approvedEditRequests = {}; _overallEditRequest = null; _markAuditByRoll.clear(); _error = null; _message = null; });
  }

  Future<void> _loadStudents() async {
    final code = _testCode.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      const validationMessage = 'Enter a test code to continue.';
      setState(() { _error = validationMessage; _message = null; });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text(validationMessage),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() { _loading = true; _markAuditByRoll.clear(); _error = null; _message = null; });
    try {
      final response = await _api.get(
        '/regular-mark-entry/${Uri.encodeComponent(code)}',
        queryParameters: {'facultyId': widget.facultyId},
      );
      final data = response.data;
      final test = data is Map && data['test'] is Map
          ? Map<String, dynamic>.from(data['test'] as Map)
          : <String, dynamic>{};
      final raw = data is Map ? data['students'] : null;
      final loaded = raw is List
          ? raw.whereType<Map>().map((row) => _RegularMarkStudent(
                rollNo: (row['roll_no'] ?? '').toString(),
                name: (row['name'] ?? '').toString(),
              )).toList()
          : <_RegularMarkStudent>[];
      final marksRaw = data is Map ? data['marks'] : null;
      final marksByRoll = <String, Map<String, dynamic>>{};
      if (marksRaw is List) {
        for (final row in marksRaw.whereType<Map>()) {
          marksByRoll[(row['roll_no'] ?? '').toString().trim().toUpperCase()] = Map<String, dynamic>.from(row);
        }
      }
      for (final student in loaded) {
        final saved = marksByRoll[student.rollNo.trim().toUpperCase()];
        if (saved != null) {
          student.marks.text = (saved['marks_obtained'] ?? '').toString();
          _markAuditByRoll[student.rollNo.trim().toUpperCase()] = saved;
        }
      }
      final savedDate = DateTime.tryParse((test['test_date'] ?? '').toString());
      if (savedDate != null) _testDate = savedDate;
      // Preserve existing test metadata so an admin can correct marks only.
      _chapter.text = (test['chapter'] ?? '').toString();
      _portions.text = (test['portion'] ?? '').toString();
      if (loaded.isEmpty) throw DioException(
        requestOptions: RequestOptions(path: '/regular-mark-entry'),
        response: Response(
          requestOptions: RequestOptions(path: '/regular-mark-entry'),
          statusCode: 404,
          data: {'error': 'No students'},
        ),
      );
      if (!mounted) {
        for (final student in loaded) { student.dispose(); }
        return;
      }
      for (final student in _students) { student.dispose(); }
      final approved = <String, Map<String, dynamic>>{};
      final pending = <String, Map<String, dynamic>>{};
      Map<String, dynamic>? overallEditRequest;
      if (!_isAdmin && marksByRoll.isNotEmpty) {
        try {
          final requestsResponse = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': widget.facultyId});
          final rows = requestsResponse.data is List ? (requestsResponse.data as List).whereType<Map>() : const <Map>[];
          for (final row in rows) {
            if ((row['record_type'] ?? '').toString() != 'marks' ||
                (row['test_code'] ?? '').toString().trim().toUpperCase() != code) continue;
            final roll = (row['roll_no'] ?? '').toString().trim().toUpperCase();
            final status = (row['status'] ?? '').toString();
            if (status == 'Applied') {
              final appliedAt = row['applied_at'];
              if (appliedAt != null) {
                final targets = roll == '*'
                    ? loaded.map((student) => student.rollNo.trim().toUpperCase())
                    : [roll];
                for (final targetRoll in targets) {
                  final audit = _markAuditByRoll[targetRoll];
                  if (audit != null) {
                    final previous = DateTime.tryParse((audit['updated_at'] ?? audit['entered_at'] ?? '').toString());
                    final applied = DateTime.tryParse(appliedAt.toString());
                    if (applied != null && (previous == null || applied.isAfter(previous))) {
                      audit['updated_at'] = appliedAt;
                      audit['updated_by_name'] = row['requested_by_name'] ?? widget.facultyId;
                    }
                  }
                }
              }
              continue;
            }
            if (!['Pending', 'Approved'].contains(status)) continue;
            if (roll == '*') {
              overallEditRequest = Map<String, dynamic>.from(row);
            } else if (status == 'Approved') {
              approved[roll] = Map<String, dynamic>.from(row);
            } else if (status == 'Pending') {
              pending[roll] = Map<String, dynamic>.from(row);
            }
          }
        } catch (_) {}
      }
      setState(() {
        _students = loaded; _test = test; _hasExistingMarks = marksByRoll.isNotEmpty;
        _editingExisting = marksByRoll.isEmpty; _approvedEditRequests = approved;
        _pendingEditRequests = pending; _overallEditRequest = overallEditRequest; _testCode.text = code;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _showMissing(List<_RegularMarkStudent> missing) async {
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    FocusManager.instance.primaryFocus?.unfocus();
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
    // Save only the students currently shown by the search and academic-year filters.
    // Students hidden by the filters are not included in this submission.
    final studentsToSave = _visibleStudents;
    if (studentsToSave.isEmpty) {
      setState(() => _message = 'No students are selected to save.');
      return;
    }
    final missing = studentsToSave.where((s) => s.marks.text.trim().isEmpty).toList();
    if (missing.isNotEmpty) {
      setState(() { for (final student in missing) { _markErrorsByRoll[student.rollNo] = 'Enter marks or A for absent.'; } });
      return;
    }

    final invalid = studentsToSave.where((s) {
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
      final overMax = studentsToSave.where((s) {
        final value = s.marks.text.trim().toUpperCase();
        return value != 'A' && (int.tryParse(value) ?? 0) > maxMarks;
      }).toList();
      if (overMax.isNotEmpty) {
        setState(() { for (final student in overMax) { _markErrorsByRoll[student.rollNo] = 'Cannot exceed $maxMarks.'; } });
        return;
      }
    }

    final absent = studentsToSave.where((s) => s.marks.text.trim().toUpperCase() == 'A').toList();
    if (!await _confirmAbsent(absent)) return;
    if (!await _confirmSubmit()) return;

    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final records = studentsToSave.map((s) => {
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reportDate() {
    final date = DateTime.tryParse((_test?['test_date'] ?? '').toString());
    if (date == null) return _testDateString;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _exportSavedMarks() async {
    final reportStudents = _visibleStudents;
    if (reportStudents.isEmpty) {
      _showMessage('No students found for the selected academic year.');
      return;
    }
    if (!_visibleHasSavedMarks || _test == null) {
      _showMessage('No saved marks are available for the selected academic year.');
      return;
    }
    String format = 'PDF';
    bool withColour = true;
    FocusManager.instance.primaryFocus?.unfocus();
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
      final rows = reportStudents.map((student) {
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
                  pw.Text('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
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
        const double width = 1200, margin = 48, headerHeight = 360, rowHeight = 76;
        final height = headerHeight + rows.length * rowHeight + 80;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
        canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
        void drawText(String text, double x, double y, double size, {bool bold = false}) {
          final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF171717))), textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: width - x - margin);
          painter.paint(canvas, Offset(x, y));
        }
        drawText('INTELLEKT – Student Marks Report', margin, 38, 34, bold: true);
        drawText('Academic Year: ${_academicYear.isEmpty ? 'All Academic Years' : _academicYear}', margin, 112, 23);
        drawText('Class: $className', margin, 150, 23); drawText('Subject: $subject', margin, 188, 23);
        drawText('Portion: $fullPortion', margin, 226, 23); drawText('Date: ${_reportDate()}', margin, 264, 23);
        drawText('Maximum marks: $maximum', margin, 302, 23);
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
      appBar: GradientAppBar(
        title: const Text('Regular Batch – Enter Marks'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Enter test code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                    child: _loading ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2)) : const Text('Load students'),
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
            FadeSlideIn(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTones.header,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppTones.depth(1.5),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeaderChip(icon: Icons.account_balance_rounded, label: 'Board: ${_test?['board'] ?? '-'}'),
                    HeaderChip(icon: Icons.class_rounded, label: 'Class: ${_test?['class'] ?? '-'}'),
                    HeaderChip(icon: Icons.menu_book_rounded, label: 'Subject: ${_test?['subject'] ?? '-'}'),
                    HeaderChip(icon: Icons.star_rounded, label: 'Maximum marks: ${_test?['total_marks'] ?? '-'}'),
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
            if ((_visibleHasSavedMarks && !_saving) || (_hasExistingMarks && _isAdmin))
              Row(
                children: [
                  if (_visibleHasSavedMarks && !_saving)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportSavedMarks,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export Report'),
                      ),
                    )
                  else
                    const Spacer(),
                  if (_hasExistingMarks && _isAdmin)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => setState(() => _editingExisting = !_editingExisting),
                        icon: Icon(_editingExisting ? Icons.lock_outline : Icons.edit_outlined),
                        label: Text(_editingExisting ? 'Finish editing' : 'Edit saved marks'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: _studentSearch,
                    focusNode: _studentSearchFocus,
                    decoration: const InputDecoration(
                      labelText: 'Search student by name or roll number',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _studentQuery = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _academicYear,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Academic Years')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() => _academicYear = value ?? ''),
                  ),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: Text('Marks (A if absent)', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (_visibleStudents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('No students match this search and academic year.'),
              ),
            ..._visibleStudents.map((student) => Card(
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
                      enabled: !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) || _isAdmin || _editingExisting || _approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) || _overallEditRequest?['status'] == 'Approved',
                      readOnly: _markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase()) && (!_isAdmin || !_editingExisting) && !_approvedEditRequests.containsKey(student.rollNo.trim().toUpperCase()) && _overallEditRequest?['status'] != 'Approved',
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [MarksEntryInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '0 / A',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        errorText: _markErrorsByRoll[student.rollNo],
                        errorMaxLines: 3,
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
            if (_chapterError != null || _portionsError != null || _markErrorsByRoll.isNotEmpty)
              _notice([
                if (_chapterError != null) _chapterError!,
                if (_portionsError != null) _portionsError!,
                ..._markErrorsByRoll.entries.map((entry) => '${entry.key}: ${entry.value}'),
              ].join('\n'), error: true),
            if (_visibleStudents.any((student) => !_markAuditByRoll.containsKey(student.rollNo.trim().toUpperCase())) ||
                (_isAdmin && _editingExisting) ||
                (_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'))
              ElevatedButton(onPressed: _saving ? null : _saveMarks,
                child: _saving ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2))
                  : Text(_hasExistingMarks && !_isAdmin && _overallEditRequest?['status'] == 'Approved'
                      ? 'Save All Approved Edits'
                      : _hasExistingMarks ? 'Save New Marks' : 'Save Marks')),
            if (_error != null) _notice(_error!, error: true),
            if (_message != null) _notice(_message!, error: false),
            if (_visibleHasSavedMarks && !_saving)
              OutlinedButton.icon(onPressed: _exportSavedMarks, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Report')),
          ],
        ],
      )),
    );
  }
}
