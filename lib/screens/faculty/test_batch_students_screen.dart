import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';
import '../../widgets/academic_year_prefix_filter.dart';
import 'student_job.dart';

/// Test Batch student management for authorized Admin and Faculty users.
class TestBatchStudentsScreen extends StatefulWidget {
  final String adminId;

  /// Set when the student list opens this page for one job only.
  final StudentJob? job;
  final Map<String, dynamic> jobStudent;

  const TestBatchStudentsScreen({
    super.key,
    required this.adminId,
    this.job,
    this.jobStudent = const {},
  });

  @override
  State<TestBatchStudentsScreen> createState() => _TestBatchStudentsScreenState();
}

class _TestBatchStudentsScreenState extends State<TestBatchStudentsScreen> {
  final ApiClient _api = ApiClient();
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _roll = TextEditingController();
  final _className = TextEditingController();
  final _board = TextEditingController();
  final _subjects = TextEditingController();
  final _password = TextEditingController();
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _series = [];
  String? _physicsSeriesId;
  String? _mathematicsSeriesId;
  bool _sameSeriesForBoth = true;
  String? _editingRoll;
  // Academic year (needed by the server to make the roll number) and the
  // student's other details, kept so an edit does not wipe them: the server
  // overwrites every field it is sent, and blanks the ones it is not.
  String? _yearFrom;
  String? _yearTo;
  Map<String, dynamic> _editingExtras = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _formError;
  String? _actionError;
  String? _exportingReportRollNo;
  int _page = 0;
  String _academicYear = '';

  String _academicYearForStudent(Map<String, dynamic> student) {
    final from = (student['academic_year_from'] ?? '').toString().trim();
    final to = (student['academic_year_to'] ?? '').toString().trim();
    if (from.isNotEmpty && to.isNotEmpty) return '$from-$to';

    final roll = (student['roll_no'] ?? '').toString().trim().toUpperCase();
    final prefix = RegExp(r'^(\d{2})').firstMatch(roll)?.group(1);
    if (prefix != null) {
      final startYear = 2000 + int.parse(prefix);
      return '$startYear-${startYear + 1}';
    }
    return '';
  }

  List<String> get _availableAcademicYears => _students
      .map(_academicYearForStudent)
      .where((year) => year.isNotEmpty)
      .toSet()
      .toList()
    ..sort();

  List<Map<String, dynamic>> get _visibleStudents => _students.where((student) {
    if (_academicYear.isEmpty) return true;
    final year = _academicYearForStudent(student);
    if (year.isNotEmpty) return year == _academicYear;
    return matchesAcademicYearPrefix(
      (student['roll_no'] ?? '').toString(),
      _academicYear,
    );
  }).toList();

  String _testSeriesNumber(Map<String, dynamic> student) {
    var seriesName = student['test_series_name']?.toString() ?? '';
    if (seriesName.isEmpty || seriesName == '-') {
      final seriesId = student['test_series_id']?.toString();
      final matchedSeries = _series.where((series) => series['id']?.toString() == seriesId);
      if (matchedSeries.isNotEmpty) {
        seriesName = matchedSeries.first['name']?.toString() ?? '';
      }
    }
    final match = RegExp(r'\d+').firstMatch(seriesName);
    return match?.group(0) ?? '-';
  }
  static const int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    if (widget.job == null) {
      _load();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runJob());
    }
  }

  bool _changed = false;

  Future<void> _runJob() async {
    final job = widget.job!;
    if (job == StudentJob.edit) {
      await _load(); // the form needs the test series
      if (!mounted) return;
      if (_error == null) {
        setState(() => _loading = true);
        await _edit(widget.jobStudent);
        // The closing form still uses this page's text fields.
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    } else if (job == StudentJob.delete) {
      setState(() => _loading = false);
      await _delete(widget.jobStudent['roll_no'].toString());
    } else {
      await _exportStudentReport(widget.jobStudent);
      _actionError = null; // already shown by the export
    }
    if (!mounted) return;
    final problem = _error ?? _actionError;
    final messenger = ScaffoldMessenger.of(context);
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
    } else if (_changed) {
      messenger.showSnackBar(SnackBar(
        content: Text(job == StudentJob.delete
            ? 'Student deleted successfully.'
            : 'Student updated successfully.'),
      ));
    }
    Navigator.of(context).pop(_changed);
  }

  /// After a save or delete: the list itself reloads when a job is done.
  Future<void> _reload() async {
    _changed = true;
    if (widget.job == null) await _load();
  }

  @override
  void dispose() {
    _search.dispose(); _name.dispose(); _roll.dispose(); _className.dispose();
    _board.dispose(); _subjects.dispose(); _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _api.get('/test-batch/series', queryParameters: {'adminId': widget.adminId}),
        _api.get('/test-batch/students', queryParameters: {
          'adminId': widget.adminId,
          if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(),
        }),
      ]);
      final seriesData = results[0].data;
      final studentsData = results[1].data;
      if (!mounted) return;
      setState(() {
        final rawSeries = seriesData is Map ? seriesData['series'] : null;
        _series = rawSeries is List
            ? rawSeries.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : [];
        final rawStudents = studentsData is Map ? studentsData['students'] : null;
        _students = rawStudents is List
            ? rawStudents.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : [];
        final defaultSeries = _series.isEmpty ? null : _series.first['id']?.toString();
        _physicsSeriesId ??= defaultSeries;
        _mathematicsSeriesId ??= _physicsSeriesId ?? defaultSeries;
        _page = 0;
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() {
        _error = readableError(error);
        _loading = false;
      });
    }
  }

  void _clearForm() {
    _editingRoll = null;
    _formError = null;
    _name.clear(); _roll.clear(); _className.clear(); _board.clear();
    _subjects.clear(); _password.clear();
    _yearFrom = null; _yearTo = null; _editingExtras = {};
    _physicsSeriesId = _series.isEmpty ? null : _series.first['id']?.toString();
    _mathematicsSeriesId = _physicsSeriesId;
    _sameSeriesForBoth = true;
  }

  Future<void> _edit(Map<String, dynamic> student) async {
    final roll = student['roll_no']?.toString() ?? '';
    Map<String, dynamic> full;
    try {
      final response = await _api.get('/test-batch/student/${Uri.encodeComponent(roll)}');
      final data = response.data;
      final row = data is Map ? (data['student'] ?? data) : null;
      if (row is! Map) throw Exception('Could not load this student. Please try again.');
      full = Map<String, dynamic>.from(row);
    } catch (error) {
      if (mounted) setState(() => _actionError = readableError(error));
      return;
    }
    if (!mounted) return;
    String? year(Object? v) {
      final t = (v ?? '').toString().trim();
      return RegExp(r'^\d{4}$').hasMatch(t) ? t : null;
    }
    final dob = (full['date_of_birth'] ?? '').toString();
    setState(() {
      _actionError = null;
      _yearFrom = year(full['academic_year_from']);
      _yearTo = year(full['academic_year_to']);
      _editingExtras = {
        for (final key in const ['mode_of_education', 'phone', 'email', 'school_name', 'parent_name', 'secondary_contact', 'reference'])
          if (full[key] != null && full[key].toString().trim().isNotEmpty) key: full[key].toString().trim(),
        if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dob)) 'date_of_birth': dob.substring(0, 10),
      };
      _editingRoll = student['roll_no']?.toString();
      _roll.text = _editingRoll ?? '';
      _name.text = student['name']?.toString() ?? '';
      _className.text = student['class']?.toString() ?? '';
      _board.text = student['board']?.toString() ?? '';
      _subjects.text = student['subjects']?.toString() ?? '';
      final legacySeries = student['test_series_id']?.toString();
      _physicsSeriesId = (student['physics_test_series_id'] ?? legacySeries)?.toString();
      _mathematicsSeriesId = (student['mathematics_test_series_id'] ?? legacySeries)?.toString();
      _sameSeriesForBoth = _physicsSeriesId == _mathematicsSeriesId;
      _password.clear();
    });
    await _showForm();
  }

  static String? _boardChoice(String saved) {
    final key = saved.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    for (final choice in const ['State Board', 'CBSE', 'ICSE', 'ISC']) {
      if (choice.replaceAll(' ', '').toUpperCase() == key) return choice;
    }
    return null;
  }

  /// Same choices as the enquiry form: this year and the next few. A saved
  /// year outside that range is kept so the edit form still shows it.
  List<String> _yearOptions(int count, String? keep) {
    final now = DateTime.now().year;
    final years = List.generate(count, (i) => (now + i).toString());
    if (keep != null && !years.contains(keep)) years.insert(0, keep);
    return years;
  }

  Future<void> _showForm() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheetState) =>
        Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_editingRoll == null ? 'Add Test Batch Student' : 'Edit Test Batch Student',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.primary)),
              const SizedBox(height: 12),
              TextField(controller: _roll, enabled: _editingRoll == null,
                decoration: const InputDecoration(labelText: 'Roll number (IAT001)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Student name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                value: const ['10', '11', '12'].contains(_className.text) ? _className.text : null,
                decoration: const InputDecoration(labelText: 'Class', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: '10', child: Text('Class 10')),
                  DropdownMenuItem(value: '11', child: Text('Class 11')),
                  DropdownMenuItem(value: '12', child: Text('Class 12')),
                ],
                validator: (value) => value == null ? 'Select a class' : null,
                onChanged: (value) {
                  if (value != null) {
                    _className.text = value;
                    setSheetState(() {});
                  }
                },
              ),
              const SizedBox(height: 10),
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 6),
                  child: Text('Academic Year', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              Row(children: [
                Expanded(child: DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white,
                  value: _yearFrom,
                  decoration: const InputDecoration(labelText: 'From', border: OutlineInputBorder()),
                  items: _yearOptions(4, _yearFrom).map((y) => DropdownMenuItem(value: y, child: Text(y))).toList(),
                  onChanged: (value) => setSheetState(() {
                    _yearFrom = value;
                    if (_yearTo != null && value != null && int.parse(_yearTo!) <= int.parse(value)) _yearTo = null;
                  }),
                )),
                const SizedBox(width: 10),
                Expanded(child: DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white,
                  value: _yearTo,
                  decoration: const InputDecoration(labelText: 'To', border: OutlineInputBorder()),
                  items: _yearOptions(5, _yearTo)
                      .where((y) => _yearFrom == null || int.parse(y) > int.parse(_yearFrom!))
                      .map((y) => DropdownMenuItem(value: y, child: Text(y))).toList(),
                  onChanged: (value) => setSheetState(() => _yearTo = value),
                )),
              ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                // Saved boards can differ in case or spacing ("Isc",
                // "Stateboard"); show the matching choice instead of a blank.
                value: _boardChoice(_board.text),
                decoration: const InputDecoration(labelText: 'Board', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'State Board', child: Text('State Board')),
                  DropdownMenuItem(value: 'CBSE', child: Text('CBSE')),
                  DropdownMenuItem(value: 'ICSE', child: Text('ICSE')),
                  DropdownMenuItem(value: 'ISC', child: Text('ISC')),
                ],
                onChanged: (value) {
                  _board.text = value ?? '';
                  setSheetState(() {});
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                value: const ['Mathematics', 'Physics', 'Both'].contains(_subjects.text)
                    ? _subjects.text
                    : null,
                decoration: const InputDecoration(labelText: 'Enrolled Subjects', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'Mathematics', child: Text('Mathematics')),
                  DropdownMenuItem(value: 'Physics', child: Text('Physics')),
                  DropdownMenuItem(value: 'Both', child: Text('Both')),
                ],
                validator: (value) => value == null ? 'Select enrolled subjects' : null,
                onChanged: (value) {
                  _subjects.text = value ?? '';
                  setSheetState(() {});
                },
              ),
              const SizedBox(height: 10),
              if (_subjects.text == 'Both') ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Same for both'),
                  value: _sameSeriesForBoth,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (value) => setSheetState(() {
                    _sameSeriesForBoth = value ?? false;
                    if (_sameSeriesForBoth) _mathematicsSeriesId = _physicsSeriesId;
                  }),
                ),
              ],
              if (_subjects.text == 'Physics' || _subjects.text == 'Both') ...[
                DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                  value: _series.any((s) => s['id'].toString() == _physicsSeriesId) ? _physicsSeriesId : null,
                  decoration: const InputDecoration(labelText: 'Physics Test Series', border: OutlineInputBorder()),
                  items: _series.map((s) => DropdownMenuItem(
                    value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Series'))).toList(),
                  validator: (value) => value == null ? 'Select Physics Test Series' : null,
                  onChanged: (value) => setSheetState(() {
                    _physicsSeriesId = value;
                    if (_sameSeriesForBoth) _mathematicsSeriesId = value;
                  }),
                ),
                const SizedBox(height: 10),
              ],
              if (_subjects.text == 'Mathematics' || _subjects.text == 'Both') ...[
                DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                  value: _series.any((s) => s['id'].toString() == _mathematicsSeriesId) ? _mathematicsSeriesId : null,
                  decoration: const InputDecoration(labelText: 'Mathematics Test Series', border: OutlineInputBorder()),
                  items: _series.map((s) => DropdownMenuItem(
                    value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Series'))).toList(),
                  validator: (value) => value == null ? 'Select Mathematics Test Series' : null,
                  onChanged: (value) => setSheetState(() {
                    _mathematicsSeriesId = value;
                    _sameSeriesForBoth = _physicsSeriesId == _mathematicsSeriesId;
                  }),
                ),
              ],
              const SizedBox(height: 10),
              TextField(controller: _password, obscureText: true,
                decoration: const InputDecoration(labelText: 'Password (optional)', border: OutlineInputBorder())),
              const SizedBox(height: 14),
              if (_formError != null) Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ErrorNotice(_formError!),
              ),
              FilledButton(
                onPressed: _saving ? null : () async {
                  if (_roll.text.trim().isEmpty || _name.text.trim().isEmpty ||
                      _className.text.trim().isEmpty || _subjects.text.trim().isEmpty || _physicsSeriesId == null || _mathematicsSeriesId == null) {
                    setSheetState(() => _formError = 'Complete the roll number, name, class, subjects, Physics Test Series and Mathematics Test Series fields.');
                    return;
                  }
                  if (_yearFrom == null || _yearTo == null) {
                    setSheetState(() => _formError = 'Select Academic Year From and Academic Year To.');
                    return;
                  }
                  if (int.parse(_yearTo!) <= int.parse(_yearFrom!)) {
                    setSheetState(() => _formError = 'Academic Year To must be later than Academic Year From.');
                    return;
                  }
                  setSheetState(() => _formError = null);
                  await _save();
                  setSheetState(() {});
                  if (mounted && _error == null && _formError == null) Navigator.of(sheetContext).pop();
                },
                child: Text(_saving ? 'Saving...' : 'Save Student'),
              ),
            ],
          )),
        )),
    );
  }

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    try {
      final payload = <String, dynamic>{
        'adminId': widget.adminId,
        'roll_no': _roll.text.trim().toUpperCase(),
        'name': _name.text.trim(),
        'class': _className.text.trim(),
        'board': _board.text.trim(),
        'subjects': _subjects.text.trim(),
        'test_series_id': int.parse(_physicsSeriesId!),
        'physics_test_series_id': int.parse(_physicsSeriesId!),
        'mathematics_test_series_id': int.parse(_mathematicsSeriesId!),
        if (_password.text.isNotEmpty) 'password': _password.text,
        'academic_year_from': _yearFrom,
        'academic_year_to': _yearTo,
        if (_editingRoll != null) ..._editingExtras,
      };
      if (_editingRoll == null) {
        await _api.post('/test-batch/students', data: payload);
      } else {
        await _api.put('/test-batch/students/${Uri.encodeComponent(_editingRoll!)}', data: payload);
      }
      _clearForm();
      await _reload();
    } catch (error) {
      if (mounted) setState(() => _formError = readableError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(String roll) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Test Batch student?'),
        content: Text('Delete $roll? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    // Closing the menu and the dialog gives focus back to the search box,
    // which brings the keyboard up again; drop it before and after.
    FocusManager.instance.primaryFocus?.unfocus();
    if (confirmed != true) return;
    if (widget.job != null && mounted) setState(() => _loading = true);
    try {
      await _api.delete('/test-batch/students/${Uri.encodeComponent(roll)}',
        data: {'adminId': widget.adminId});
      await _reload();
      FocusManager.instance.primaryFocus?.unfocus();
    } catch (error) {
      if (mounted) setState(() => _actionError = readableError(error));
    }
  }

  String _reportValue(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == 'null' ? '-' : text;
  }

  String _reportDate(dynamic value) {
    final raw = _reportValue(value);
    if (raw == '-') return raw;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw.length >= 10 ? raw.substring(0, 10) : raw;
    return '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
  }

  Future<void> _exportStudentReport(Map<String, dynamic> selectedStudent) async {
    final roll = _reportValue(selectedStudent['roll_no']);
    if (roll == '-' || _exportingReportRollNo != null) return;

    setState(() {
      _actionError = null;
      _exportingReportRollNo = roll;
    });

    try {
      final response = await _api.get(
        '/test-batch/student-report/${Uri.encodeComponent(roll)}',
        queryParameters: {'adminId': widget.adminId},
      );
      if (response.data is! Map) {
        throw Exception('Invalid student report response.');
      }

      final data = Map<String, dynamic>.from(response.data as Map);
      final student = data['student'] is Map
          ? Map<String, dynamic>.from(data['student'] as Map)
          : selectedStudent;
      final rawTests = data['tests'];
      final tests = rawTests is List
          ? rawTests.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList()
          : <Map<String, dynamic>>[];

      // A report should contain only tests where a mark was actually saved.
      // "A" is a valid recorded mark for an absent student; null/blank values
      // mean marks have not yet been entered and must be excluded.
      final markedTests = tests.where((test) {
        final value = (test['marks_obtained'] ?? test['marks'] ?? '').toString().trim();
        return value.isNotEmpty && value != '-' && value.toLowerCase() != 'null';
      }).toList();

      if (markedTests.isEmpty) {
        throw Exception('No marks have been entered for this student yet.');
      }

      final pdf = pw.Document();

      List<pw.Widget> buildSubjectSection(String subject) {
        final isMaths = subject == 'Mathematics';
        final subjectTests = markedTests.where((test) {
          final name = (test['subject_name'] ?? '').toString().trim().toLowerCase();
          return isMaths
              ? name == 'mathematics' || name == 'maths'
              : name == 'physics';
        }).toList();

        final seriesName = _reportValue(
          isMaths
              ? student['mathematics_test_series_name']
              : student['physics_test_series_name'],
        );

        final tableRows = subjectTests.map((test) {
          final maxMarks = _reportValue(test['total_marks'] ?? test['marks_total']);
          return [
            _reportValue(test['test_code']),
            maxMarks,
            _reportValue(test['marks_obtained']),
          ];
        }).toList();

        if (tableRows.isEmpty) return <pw.Widget>[];

        return [
          pw.SizedBox(height: 14),
          pw.Text(subject, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.Text('Assigned Test Series: $seriesName', style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
              headers: const ['Test Code', 'Max Marks', 'Marks'],
              data: tableRows,
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.6),
              cellAlignment: pw.Alignment.centerLeft,
            ),
        ];
      }

      pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(30, 34, 30, 34),
        maxPages: 200,
        build: (context) => [
          pw.Text(
            'INTELLEKT Student Report',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            width: 310,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: PdfColors.grey600, width: 0.8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Student: ${_reportValue(student['name'])}', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 3),
                pw.Text('Roll No: ${_reportValue(student['roll_no'])}', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 3),
                pw.Text('Class: ${_reportValue(student['class'])}', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 3),
                pw.Text('Board: ${_reportValue(student['board'])}', style: const pw.TextStyle(fontSize: 10)),
              ],
            ),
          ),
          ...buildSubjectSection('Mathematics'),
          ...buildSubjectSection('Physics'),
        ],
      ));

      final bytes = await pdf.save();
      if (bytes.isEmpty) throw Exception('The generated PDF is empty.');

      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Test Batch student report',
        fileName: 'test_batch_report_${roll.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.pdf',
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        bytes: bytes,
      );

      if (savedPath == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('PDF export was cancelled. No file was saved.')),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Student report PDF saved successfully.')),
        );
      }
    } catch (error, stackTrace) {
      debugPrint('Test Batch PDF export failed for $roll: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        final message =
            readableError(error, title: 'Could not create student report');
        setState(() => _actionError = message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingReportRollNo = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.job != null) {
      return StudentJobView(
        busy: _loading,
        locked: widget.job == StudentJob.delete,
      );
    }
    final start = _page * _pageSize;
    final visibleStudents = _visibleStudents;
    final pageRows = visibleStudents.skip(start).take(_pageSize).toList();
    final pages = (visibleStudents.length / _pageSize).ceil().clamp(1, 999999);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        title: const Text('Test Batch Students'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () { _clearForm(); _showForm(); },
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Student'),
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        children: [
          TextField(controller: _search, onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: 'Search name or roll number',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search)),
            )),
          if (_students.isNotEmpty) RevealCard(
            color: AppColors.surface,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Academic Year Filter',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _availableAcademicYears.contains(_academicYear) ? _academicYear : '',
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Academic Year',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All')),
                      ..._availableAcademicYears.map((year) {
                        final parts = year.split('-');
                        final label = parts.length == 2
                            ? '${parts[0].substring(parts[0].length - 2)}-${parts[1].substring(parts[1].length - 2)}'
                            : year;
                        return DropdownMenuItem(value: year, child: Text(label));
                      }),
                    ],
                    onChanged: (value) => setState(() {
                      _academicYear = value ?? '';
                      _page = 0;
                    }),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ErrorNotice(_error!)),
          if (_loading) const Padding(
            padding: EdgeInsets.all(24), child: Center(child: AppLoader())),
          if (!_loading && visibleStudents.isEmpty)
            const RevealCard(child: ListTile(title: Text('No Test Batch students found.'))),
          ...pageRows.map((student) => RevealCard(
            child: ListTile(
              title: Text(student['name']?.toString() ?? '-',
                style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('Roll: ${student['roll_no'] ?? '-'} · Class: ${student['class'] ?? '-'}\nBoard: ${student['board'] ?? '-'} · Test Series: ${_testSeriesNumber(student)}'),
              isThreeLine: true,
              trailing: _exportingReportRollNo == student['roll_no']?.toString()
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: AppLoader(strokeWidth: 2),
                    )
                  : PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'report') _exportStudentReport(student);
                  if (value == 'edit') _edit(student);
                  if (value == 'delete') _delete(student['roll_no'].toString());
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'report', child: Text('Export Student Report (PDF)')),
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
          )),
          if (_actionError != null) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ErrorNotice(_actionError!),
          ),
          if (_students.isNotEmpty) Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Page ${_page + 1} of $pages'),
              Row(children: [
                IconButton(onPressed: _page > 0 ? () => setState(() => _page--) : null,
                  icon: const Icon(Icons.chevron_left)),
                IconButton(onPressed: _page + 1 < pages ? () => setState(() => _page++) : null,
                  icon: const Icon(Icons.chevron_right)),
              ]),
            ],
          ),
        ],
      )),
    );
  }
}
