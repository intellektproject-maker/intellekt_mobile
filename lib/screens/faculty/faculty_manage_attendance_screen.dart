import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';
import '../../widgets/academic_year_range_filter.dart';

class FacultyManageAttendanceScreen extends StatefulWidget {
  final String facultyId;
  final bool embedded;
  const FacultyManageAttendanceScreen({super.key, required this.facultyId, this.embedded = false});

  @override
  State<FacultyManageAttendanceScreen> createState() => _FacultyManageAttendanceScreenState();
}

class _FacultyManageAttendanceScreenState extends State<FacultyManageAttendanceScreen> {
  final _api = ApiClient();
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _rows = [];
  String? _classBoard;
  String _subject = '';
  DateTime _from = DateTime.now().subtract(const Duration(days: 7));
  DateTime _to = DateTime.now();
  bool _loadingClasses = true;
  bool _loading = false;
  String? _error;
  String? _classError;
  String? _dateError;
  String? _actionMessage;
  bool _actionIsError = true;
  String _academicYearFrom = '', _academicYearTo = '';
  List<Map<String, dynamic>> get _visibleRows => filterStudentsByAcademicYear(_rows, fromYear: _academicYearFrom, toYear: _academicYearTo);

  @override
  void initState() { super.initState(); _loadClasses(); }

  Future<void> _loadClasses() async {
    try {
      final res = await _api.get('/classes');
      _classes = res.data is List ? (res.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
    } catch (e) { _error = readableError(e); }
    finally { if (mounted) setState(() => _loadingClasses = false); }
  }

  String _date(DateTime d) => d.toIso8601String().split('T').first;

  String _displayAttendanceDate(dynamic value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return '-';
    final datePart = raw.length >= 10 ? raw.substring(0, 10) : raw;
    final parsed = DateTime.tryParse(datePart);
    if (parsed == null) return raw;
    return DateFormat('dd MMM yyyy').format(parsed);
  }

  String _displaySubject(Map<String, dynamic> row) {
    final name = (row['subject_name'] ?? '').toString().trim();
    if (name.isNotEmpty && name != '1' && name != '2') return name;
    final id = (row['subject_id'] ?? name).toString().trim();
    if (id == '1') return 'Maths';
    if (id == '2') return 'Physics';
    return id.isEmpty ? '-' : id;
  }
  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(context: context, initialDate: from ? _from : _to, firstDate: DateTime(now.year - 5), lastDate: now);
    if (picked != null && mounted) setState(() { if (from) { _from = picked; } else { _to = picked; } });
  }

  Future<void> _search({bool todayOnly = false}) async {
    if (_classBoard == null) { setState(() { _classError = 'Select a class.'; _dateError = null; }); return; }
    if (!todayOnly && _from.isAfter(_to)) { setState(() { _dateError = 'From date must be before To date.'; _classError = null; }); return; }
    setState(() { _classError = null; _dateError = null; });
    setState(() { _loading = true; _error = null; _rows = []; });
    try {
      final params = <String, dynamic>{
        'mode': todayOnly ? 'markedToday' : 'report',
        'class': _classBoard,
        if (todayOnly) 'subject': int.parse(_subject),
        if (!todayOnly) 'from': _date(_from),
        if (!todayOnly) 'to': _date(_to),
        if (!todayOnly && _subject.isNotEmpty) 'subject': int.parse(_subject),
      };
      final res = await _api.get('/attendance', queryParameters: params);
      if (res.data is! List) throw Exception('Unexpected attendance response.');
      _rows = (res.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) { _error = readableError(e); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _edit(Map<String, dynamic> row) async {
    final facultyId = widget.facultyId.trim().toUpperCase();
    if (facultyId != 'IG001' && facultyId != 'IG002') return;
    final current = (row['status'] ?? 'Present').toString();
    final selected = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(
      title: Text('Update attendance: ${row['name'] ?? row['student_name'] ?? row['roll_no'] ?? ''}'),
      children: ['Present', 'Absent'].map((s) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx, s), child: Row(children: [Icon(s == 'Present' ? Icons.check_circle_outline : Icons.cancel_outlined), const SizedBox(width: 10), Text(s), if (s == current) const Spacer(), if (s == current) const Icon(Icons.check, size: 16)]))).toList(),
    ));
    if (selected == null || selected == current) return;
    final dateText = (row['attendance_date'] ?? '').toString().split('T').first;
    try {
      await _api.put('/attendance', data: {
        'records': [{'roll_no': row['roll_no'], 'status': selected}],
        'subject': row['subject_id'],
        'facultyId': facultyId,
        'date': dateText,
      });
      if (!mounted) return;
      setState(() {
        final i = _rows.indexWhere((r) => (r['roll_no'] ?? '') == (row['roll_no'] ?? '') && (r['attendance_date'] ?? '') == (row['attendance_date'] ?? '') && (r['subject_id'] ?? '') == (row['subject_id'] ?? ''));
        if (i >= 0) _rows[i]['status'] = selected;
      });
      setState(() { _actionMessage = 'Attendance updated successfully.'; _actionIsError = false; });
    } catch (e) {
      if (mounted) setState(() { _actionMessage = readableError(e, title: 'Could not update attendance'); _actionIsError = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportBody = ListView(padding: const EdgeInsets.all(16), children: [
        RevealCard(color: AppColors.surface, elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_loadingClasses) const LinearProgressIndicator(),
          DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, value: _classBoard, isExpanded: true, decoration: InputDecoration(labelText: 'Class / Board', border: const OutlineInputBorder(), errorText: _classError), items: _classes.map((c) { final b = (c['board'] ?? '').toString(); final cl = (c['class'] ?? c['class_name'] ?? '').toString(); return DropdownMenuItem(value: '$b-$cl', child: Text('$b-$cl')); }).toList(), onChanged: (v) => setState(() { _classBoard = v; _classError = null; })),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, value: _subject, decoration: const InputDecoration(labelText: 'Subject (optional for report)', border: OutlineInputBorder()), items: const [DropdownMenuItem(value: '', child: Text('All subjects')), DropdownMenuItem(value: '1', child: Text('Maths')), DropdownMenuItem(value: '2', child: Text('Physics'))], onChanged: (v) => setState(() => _subject = v ?? '')),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: OutlinedButton(onPressed: () => _pickDate(true), child: Text('From: ${_date(_from)}'))), const SizedBox(width: 8), Expanded(child: OutlinedButton(onPressed: () => _pickDate(false), child: Text('To: ${_date(_to)}')))]),
          if (_dateError != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_dateError!, style: const TextStyle(color: Colors.red, fontSize: 12))),
          FilledButton.icon(onPressed: _loading ? null : () => _search(), icon: const Icon(Icons.search), label: const Text('View attendance report')),
          OutlinedButton.icon(onPressed: _loading || _subject.isEmpty ? null : () => _search(todayOnly: true), icon: const Icon(Icons.today_outlined), label: const Text('View attendance marked today')),
        ]))),
        if (_rows.isNotEmpty) AcademicYearRangeFilter(
          students: _rows,
          fromYear: _academicYearFrom,
          toYear: _academicYearTo,
          onFromChanged: (value) => setState(() => _academicYearFrom = value ?? ''),
          onToChanged: (value) => setState(() => _academicYearTo = value ?? ''),
        ),
        if (_error != null) ErrorNotice(_error!, title: 'Could not load attendance', margin: const EdgeInsets.only(bottom: 12)),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: AppLoader())),
        if (!_loading && _visibleRows.isEmpty) const RevealCard(child: ListTile(title: Text('No attendance records loaded.'))),
        ..._visibleRows.map((r) => RevealCard(color: AppColors.surface, elevation: 0, margin: const EdgeInsets.only(bottom: 8), child: ListTile(
          title: Text((r['name'] ?? r['student_name'] ?? 'Student').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('Roll: ${r['roll_no'] ?? '-'} • ${_displayAttendanceDate(r['attendance_date'])}\nSubject: ${_displaySubject(r)}'),
          isThreeLine: true,
          trailing: (widget.facultyId.trim().toUpperCase() == 'IG001' || widget.facultyId.trim().toUpperCase() == 'IG002')
              ? TextButton(onPressed: () => _edit(r), child: Text((r['status'] ?? '-').toString()))
              : Text((r['status'] ?? '-').toString()),
        ))),
        if (_actionMessage != null && _actionIsError)
          ErrorNotice(_actionMessage!)
        else if (_actionMessage != null) RevealCard(
          color: Colors.green.shade50,
          child: Padding(padding: const EdgeInsets.all(12), child: Text(_actionMessage!, style: TextStyle(color: Colors.green.shade800))),
        ),
      ]);
    if (widget.embedded) return reportBody;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(title: const Text('Attendance Report'), foregroundColor: AppColors.primary, backgroundColor: AppColors.surface, actions: [IconButton(onPressed: () => _search(), icon: const Icon(Icons.refresh))]),
      body: PageReveal(child: reportBody),
    );
  }
}