import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';
import '../../widgets/academic_year_prefix_filter.dart';

class FacultyEnterAttendanceScreen extends StatefulWidget {
  final String facultyId;
  const FacultyEnterAttendanceScreen({super.key, required this.facultyId});

  @override
  State<FacultyEnterAttendanceScreen> createState() => _FacultyEnterAttendanceScreenState();
}

class _FacultyEnterAttendanceScreenState extends State<FacultyEnterAttendanceScreen> {
  final _api = ApiClient();
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _students = [];
  String? _classKey;
  String? _classError;
  String _subject = '1';
  DateTime _date = DateTime.now();
  Map<String, String> _attendance = {};
  final Map<String, String> _savedAttendance = {};
  final Map<String, Map<String, dynamic>> _attendanceAuditByRoll = {};
  List<Map<String, dynamic>> _editRequests = [];
  final Map<String, String> _editDrafts = {};
  String _busyRoll = '';
  String? _actionMessage;
  bool _actionIsError = true;
  String _academicYear = '';
  final TextEditingController _studentSearch = TextEditingController();
  final FocusNode _studentSearchFocus = FocusNode();
  String _studentQuery = '';
  List<String> get _availableAcademicYears {
    final years = <String>{};
    for (final student in _students) {
      final roll = _value(student['roll_no']).trim().toUpperCase();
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

  List<Map<String, dynamic>> get _visibleStudents =>
      filterStudentsByAcademicYearPrefix(_students, _academicYear).where((student) {
        final query = _studentQuery.trim().toLowerCase();
        final name = _value(student['name'] ?? student['student_name']).toLowerCase();
        final roll = _value(student['roll_no']).toLowerCase();
        return query.isEmpty || name.contains(query) || roll.contains(query);
      }).toList();

  String get _facultyId => widget.facultyId.trim().toUpperCase();
  // Admin attendance permissions are determined only by the two designated IDs.
  bool get _isAdmin => const {'IG001', 'IG002'}.contains(_facultyId);
  String get _dateKey => _date.toIso8601String().split('T').first;
  String get _selectedBoard => (_classKey ?? '').split('||').first;
  String get _selectedClass => (_classKey ?? '').split('||').length > 1 ? (_classKey ?? '').split('||')[1] : '';
  String _value(dynamic value) => (value ?? '').toString();

  void _show(String message) {
    if (!mounted) return;
    final lower = message.toLowerCase();
    final isError = lower.startsWith('could not') || lower.startsWith('load ') ||
        lower.startsWith('enter ') || lower.startsWith('select ') ||
        lower.startsWith('no attendance') || lower.startsWith('there are no') ||
        lower.startsWith('overall attendance was not') || lower.startsWith('an error') ||
        lower.startsWith('exception:');
    setState(() { _actionMessage = message; _actionIsError = isError; });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.red.shade800 : AppColors.primary,
      ));
  }

  Map<String, dynamic>? _requestFor(String roll) {
    for (final request in _editRequests) {
      if (_value(request['record_type']) == 'attendance' &&
          _value(request['roll_no']) != '*' &&
          _value(request['roll_no']).trim().toUpperCase() == roll.trim().toUpperCase() &&
          _value(request['attendance_date']).split('T').first == _dateKey &&
          _value(request['subject_id']) == _subject) return request;
    }
    return null;
  }
  Map<String, dynamic>? get _overallAttendanceRequest {
    for (final request in _editRequests) {
      if (_value(request['record_type']) == 'attendance' &&
          _value(request['roll_no']) == '*' &&
          _value(request['attendance_date']).split('T').first == _dateKey &&
          _value(request['subject_id']) == _subject &&
          _value(request['class_name']).toUpperCase() == _selectedClass.toUpperCase() &&
          _value(request['board']).toUpperCase() == _selectedBoard.toUpperCase() &&
          ['Pending', 'Approved'].contains(request['status'])) return request;
    }
    return null;
  }
  bool get _overallAttendanceApproved => _overallAttendanceRequest?['status'] == 'Approved';

  bool _loadingClasses = true;
  bool _loadingStudents = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() { super.initState(); _loadClasses(); }

  @override
  void dispose() {
    _studentSearch.dispose();
    _studentSearchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadClasses() async {
    setState(() { _loadingClasses = true; _error = null; });
    try {
      final response = await _api.get('/classes');
      _classes = response.data is List ? (response.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
    } catch (e) { _error = readableError(e); }
    finally { if (mounted) setState(() => _loadingClasses = false); }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(context: context, initialDate: _date.isAfter(today) ? today : _date, firstDate: DateTime(now.year - 1), lastDate: today);
    if (picked != null && mounted) setState(() { _date = picked; _students = []; _attendance = {}; _savedAttendance.clear(); _attendanceAuditByRoll.clear(); _editRequests = []; _editDrafts.clear(); });
  }

  Future<void> _loadStudents() async {
    if (_classKey == null) {
      setState(() => _classError = 'Select a class.');
      return;
    }
    setState(() => _classError = null);
    final selected = _classes.firstWhere((c) => '${c['board'] ?? ''}||${c['class'] ?? c['class_name'] ?? ''}' == _classKey);
    final board = (selected['board'] ?? '').toString();
    final cls = (selected['class'] ?? selected['class_name'] ?? '').toString();
    setState(() { _loadingStudents = true; _students = []; _attendance = {}; _savedAttendance.clear(); _attendanceAuditByRoll.clear(); _editRequests = []; _editDrafts.clear(); _error = null; });
    try {
      final response = await _api.get('/students', queryParameters: {'class': cls, 'board': board, 'subject_id': int.parse(_subject)});
      if (response.data is! List) throw Exception('Unexpected students response.');
      _students = (response.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _attendance = {for (final s in _students) (s['roll_no'] ?? '').toString(): 'Present'};
      final report = await _api.get('/attendance', queryParameters: {
        'mode': 'report', 'class': board + '-' + cls, 'from': _dateKey, 'to': _dateKey, 'subject': _subject,
      });
      if (report.data is List) {
        for (final item in (report.data as List).whereType<Map>()) {
          final row = Map<String, dynamic>.from(item);
          final roll = _value(row['roll_no']).trim();
          if (roll.isNotEmpty) {
            _savedAttendance[roll] = _value(row['status']);
            _attendanceAuditByRoll[roll] = row;
          }
        }
      }
      await _loadEditRequests();
    } catch (e) { _error = readableError(e); }
    finally { if (mounted) setState(() => _loadingStudents = false); }
  }

  Future<void> _loadEditRequests() async {
    try {
      final response = await _api.get('/record-edit-requests/mine', queryParameters: {'facultyId': _facultyId});
      if (!mounted) return;
      setState(() => _editRequests = response.data is List
          ? (response.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : []);
    } catch (_) {}
  }

  Future<void> _requestAttendanceEdit(Map<String, dynamic> student) async {
    final roll = _value(student['roll_no']).trim();
    final request = _requestFor(roll) ?? _overallAttendanceRequest;
    if (request?['status'] == 'Pending') {
      _show('Your edit request is already pending with the admin.');
      return;
    }
    if (request?['status'] == 'Approved') {
      setState(() => _editDrafts[roll] = _savedAttendance[roll] ?? 'Present');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request edit permission'),
        content: Text('Request admin approval to edit attendance for ' + roll + ' on ' + _dateKey + '?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send request')),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _busyRoll = roll);
    try {
      final current = _savedAttendance[roll] ?? 'Present';
      final response = await _api.post('/record-edit-requests', data: {
        'facultyId': _facultyId, 'recordType': 'attendance', 'roll_no': roll,
        'subject_id': int.parse(_subject), 'attendance_date': _dateKey,
        'requested_value': 'EDIT_PERMISSION',
      });
      if (!mounted) return;
      final confirmation = response.data is Map && _value(response.data['message']).isNotEmpty
          ? _value(response.data['message'])
          : 'Edit request sent to admin.';
      _show(confirmation);
      await _loadEditRequests();
    } catch (e) {
      _show('Could not send edit request: ' + readableError(e));
    } finally {
      if (mounted) setState(() => _busyRoll = '');
    }
  }

  Future<void> _applyApprovedAttendanceEdit(Map<String, dynamic> student) async {
    final roll = _value(student['roll_no']).trim();
    final request = _requestFor(roll) ?? _overallAttendanceRequest;
    final value = _editDrafts[roll] ?? _savedAttendance[roll] ?? '';
    if (request == null || request['status'] != 'Approved' || !['Present', 'Absent'].contains(value)) return;
    setState(() => _busyRoll = roll);
    try {
      await _api.post('/record-edit-requests/' + _value(request['id']) + '/apply', data: {
        'facultyId': _facultyId, 'newValue': value,
        if (_value(request['roll_no']) == '*') 'roll_no': roll,
      });
      if (!mounted) return;
      setState(() { _savedAttendance[roll] = value; _editDrafts.remove(roll); });
      _show('Approved attendance edit saved.');
      await _loadEditRequests();
    } catch (e) {
      _show('Could not save attendance edit: ' + readableError(e));
    } finally {
      if (mounted) setState(() => _busyRoll = '');
    }
  }

  Future<void> _requestOverallAttendanceEdit() async {
    if (!_visibleStudents.any((s) => _savedAttendance.containsKey(_value(s['roll_no']).trim()))) {
      _show('Load existing attendance for the selected academic year first.');
      return;
    }
    final existing = _overallAttendanceRequest;
    if (existing != null) {
      _show(existing['status'] == 'Approved' ? 'Overall attendance edit is approved.' : 'An overall attendance edit request is already pending.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Request overall edit access'),
      content: Text('Request admin approval to edit all saved attendance for the selected class, subject and date ($_dateKey)?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send request')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _busyRoll = '*');
    try {
      final response = await _api.post('/record-edit-requests', data: {
        'facultyId': _facultyId, 'recordType': 'attendance', 'roll_no': '*',
        'subject_id': int.parse(_subject), 'attendance_date': _dateKey,
        'class_name': _selectedClass, 'board': _selectedBoard,
        'requested_value': 'BULK_EDIT',
      });
      final confirmation = response.data is Map && _value(response.data['message']).isNotEmpty
          ? _value(response.data['message'])
          : 'Overall attendance edit request sent.';
      _show(confirmation);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(confirmation),
          behavior: SnackBarBehavior.floating,
        ));
      await _loadEditRequests();
    } catch (e) { _show('Could not send overall request: ' + readableError(e)); }
    finally { if (mounted) setState(() => _busyRoll = ''); }
  }

  Future<void> _saveOverallAttendanceEdits() async {
    final request = _overallAttendanceRequest;
    if (!_overallAttendanceApproved || request == null || _saving) return;
    final visibleRolls = _visibleStudents.map((s) => _value(s['roll_no']).trim()).toSet();
    final records = _editDrafts.entries
        .where((entry) => visibleRolls.contains(entry.key) &&
            _savedAttendance.containsKey(entry.key) &&
            entry.value != _savedAttendance[entry.key])
        .map((entry) => MapEntry(entry.key, entry.value))
        .toList();
    if (records.isEmpty) {
      _show('No attendance changes to save.');
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.post('/record-edit-requests/' + _value(request['id']) + '/apply-bulk', data: {
        'facultyId': _facultyId,
        'records': records.map((record) => {
          'roll_no': record.key,
          'newValue': record.value,
        }).toList(),
      });
      if (!mounted) return;
      _show('Overall attendance saved for ${records.length} student(s). Edit access is now closed.');
      await _loadStudents();
    } catch (e) {
      _show('Overall attendance was not saved. No partial changes should be applied; reload and review before retrying. ' + readableError(e));
      await _loadStudents();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _finishOverallAttendanceEdit() async {
    final request = _overallAttendanceRequest;
    if (!_overallAttendanceApproved || request == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Finish overall edit?'),
      content: const Text('This will close the overall attendance edit permission. Further changes will need new admin approval.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Finish')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _busyRoll = '*');
    try {
      await _api.post('/record-edit-requests/' + _value(request['id']) + '/finish', data: {'facultyId': _facultyId});
      _show('Overall attendance edit session completed.');
      await _loadEditRequests();
    } catch (e) { _show(readableError(e)); }
    finally { if (mounted) setState(() => _busyRoll = ''); }
  }

  Future<void> _save({bool overwrite = false}) async {
    if (_students.isEmpty) return;
    setState(() => _saving = true);
    try {
      final records = _visibleStudents.where((s) => !_savedAttendance.containsKey((s['roll_no'] ?? '').toString())).map((s) => {'roll_no': s['roll_no'], 'status': _attendance[(s['roll_no'] ?? '').toString()] ?? 'Present'}).toList();
      if (records.isEmpty) { _show('There are no new attendance records to save.'); return; }
      await _api.post('/attendance', data: {
        'records': records,
        'subject': int.parse(_subject),
        'facultyId': widget.facultyId,
        'date': _date.toIso8601String().split('T').first,
        'overwrite': overwrite,
      });
      if (!mounted) return;
      _show('Attendance saved successfully.');
      await _loadStudents();
    } catch (e) {
      final message = readableError(e);
      if (mounted && message.toLowerCase().contains('duplicate')) {
        FocusManager.instance.primaryFocus?.unfocus();
        final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Attendance already exists'),
          content: const Text('Overwrite the attendance already recorded for this class, subject and date?'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Overwrite'))],
        ));
        if (confirm == true) { await _save(overwrite: true); return; }
      } else if (mounted) {
        _show('Could not save attendance: $message');
      }
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _saveAdminAttendanceEdits() async {
    if (!_isAdmin || _editDrafts.isEmpty) return;
    setState(() => _saving = true);
    try {
      final visibleRolls = _visibleStudents.map((s) => _value(s['roll_no']).trim()).toSet();
      final records = _editDrafts.entries
          .where((entry) => visibleRolls.contains(entry.key) &&
              _savedAttendance.containsKey(entry.key) &&
              entry.value != _savedAttendance[entry.key])
          .map((entry) => {'roll_no': entry.key, 'status': entry.value})
          .toList();
      if (records.isEmpty) {
        _show('No attendance changes to save.');
        return;
      }
      await _api.put('/attendance', data: {
        'records': records,
        'subject': int.parse(_subject),
        'facultyId': _facultyId,
        'adminId': _facultyId,
        'date': _dateKey,
      });
      if (!mounted) return;
      setState(() {
        for (final record in records) {
          _savedAttendance[record['roll_no'] as String] =
              record['status'] as String;
        }
        _editDrafts.clear();
      });
      _show('Attendance updated successfully.');
      await _loadStudents();
    } catch (e) {
      _show('Could not update attendance: ' +
          readableError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _attendanceStatusRadios(
    String value,
    ValueChanged<String> onChanged,
  ) {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      children: ['Present', 'Absent'].map((status) {
        final on = value == status;
        final tone = status == 'Present' ? AppColors.success : AppColors.error;
        return Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!on) HapticFeedback.selectionClick();
              onChanged(status);
            },
            child: AnimatedScale(
              scale: on ? 1.0 : 0.94,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: on ? tone : tone.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: tone.withValues(alpha: on ? 1 : 0.35)),
                  boxShadow: on
                      ? [BoxShadow(color: tone.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 4))]
                      : const [],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      transitionBuilder: (c, a) => RotationTransition(
                        turns: Tween(begin: 0.5, end: 1.0).animate(a),
                        child: ScaleTransition(scale: a, child: c),
                      ),
                      child: Icon(
                        on
                            ? (status == 'Present' ? Icons.check_circle_rounded : Icons.cancel_rounded)
                            : Icons.circle_outlined,
                        key: ValueKey(on),
                        size: 18,
                        color: on ? Colors.white : tone,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      status,
                      style: TextStyle(
                        color: on ? Colors.white : tone,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(title: const Text('Enter Attendance'), foregroundColor: AppColors.primary, backgroundColor: AppColors.surface, actions: [IconButton(onPressed: _loadClasses, icon: const Icon(Icons.refresh))]),
      body: PageReveal(child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(color: AppColors.surface, elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_loadingClasses) const LinearProgressIndicator(),
          DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
            value: _classKey,
            isExpanded: true,
            decoration: InputDecoration(labelText: 'Class / Board', border: const OutlineInputBorder(), errorText: _classError),
            items: _classes.map((c) {
              final board = (c['board'] ?? '').toString();
              final cls = (c['class'] ?? c['class_name'] ?? '').toString();
              return DropdownMenuItem(value: '$board||$cls', child: Text('$board - $cls'));
            }).toList(),
            onChanged: (v) => setState(() { _classKey = v; _classError = null; _students = []; _attendance = {}; _savedAttendance.clear(); _editRequests = []; _editDrafts.clear(); }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
            value: _subject,
            decoration: const InputDecoration(labelText: 'Subject', border: OutlineInputBorder()),
            items: const [DropdownMenuItem(value: '1', child: Text('Maths')), DropdownMenuItem(value: '2', child: Text('Physics'))],
            onChanged: (v) => setState(() { _subject = v ?? '1'; _students = []; _attendance = {}; _savedAttendance.clear(); _editRequests = []; _editDrafts.clear(); }),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _pickDate, icon: const Icon(Icons.calendar_month_outlined), label: Text('Attendance date: ${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year}')),
          FilledButton.icon(onPressed: _loadingStudents || _loadingClasses ? null : _loadStudents, icon: const Icon(Icons.people_outline), label: Text(_loadingStudents ? 'Loading students...' : 'Load students')),
        ]))),
        if (_error != null) Card(color: Colors.red.shade50, child: ListTile(leading: const Icon(Icons.error_outline, color: Colors.red), title: const Text('Request failed'), subtitle: Text(_error!))),
        if (_loadingStudents) const Padding(padding: EdgeInsets.all(24), child: Center(child: AppLoader())),
        if (!_loadingStudents && _students.isEmpty) const Card(child: ListTile(title: Text('Select class, subject and date, then load students.'))),
        if (_visibleStudents.any((s) => _savedAttendance.containsKey(_value(s['roll_no']).trim())) && !_isAdmin) Card(
          color: Colors.amber.shade50,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Existing attendance is locked until admin approval.', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(_overallAttendanceRequest?['status'] == 'Pending'
                  ? 'Overall edit request: Pending'
                  : _overallAttendanceApproved
                      ? 'Overall edit request: Approved'
                      : 'Request permission to edit all saved attendance for this date and subject.'),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: _busyRoll == '*' || _overallAttendanceRequest != null ? null : _requestOverallAttendanceEdit,
                  icon: const Icon(Icons.edit_note),
                  label: Text(_busyRoll == '*' ? 'Sending...' : _overallAttendanceRequest?['status'] == 'Pending' ? 'Request pending' : _overallAttendanceApproved ? 'Approved' : 'Request overall edit'),
                ),
                if (_overallAttendanceApproved) FilledButton.icon(
                  onPressed: _saving || _busyRoll == '*' ? null : _saveOverallAttendanceEdits,
                  icon: _saving ? const SizedBox(width: 18, height: 18, child: AppLoader(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving overall attendance...' : 'Save Overall Attendance'),
                ),
              ]),
            ]),
          ),
        ),
        if (_students.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
          Builder(builder: (context) {
            final total = _visibleStudents.length;
            // Same status the row shows: saved rows use the draft or saved
            // value, new rows the unsaved choice.
            final present = _visibleStudents.where((st) {
              final roll = (st['roll_no'] ?? '').toString();
              final status = _savedAttendance.containsKey(roll)
                  ? (_editDrafts[roll] ?? _savedAttendance[roll] ?? 'Present')
                  : (_attendance[roll] ?? 'Present');
              return status.toString().toLowerCase() == 'present';
            }).length;
            return Padding(
              padding: const EdgeInsets.only(right: 10),
              child: ProgressRing(
                value: total == 0 ? 0 : present / total,
                size: 46,
                stroke: 5,
                color: AppColors.success,
                center: Text('$present', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.primary)),
              ),
            );
          }),
          Expanded(child: Text('${_visibleStudents.length} ${_visibleStudents.length == 1 ? 'student' : 'students'}', style: const TextStyle(fontWeight: FontWeight.w800))),
          TextButton(
            onPressed: _visibleStudents.isEmpty ? null : () => setState(() { for (final s in _visibleStudents) { _attendance[(s['roll_no'] ?? '').toString()] = 'Present'; } }),
            child: const Text('Mark all present'),
          ),
        ])),
        if (_students.isNotEmpty)
          Card(
            key: const ValueKey('attendance-student-search'),
            color: AppColors.surface,
            elevation: 0,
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
                  onChanged: (value) {
                    final keepKeyboard = _studentSearchFocus.hasFocus;
                    setState(() => _studentQuery = value);
                    if (keepKeyboard) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && _studentSearchFocus.canRequestFocus) {
                          _studentSearchFocus.requestFocus();
                        }
                      });
                    }
                  },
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
                  onChanged: (value) => setState(() {
                    _academicYear = value ?? '';
                    _editDrafts.clear();
                  }),
                ),
              ]),
            ),
          ),
        if (_visibleStudents.isEmpty && _students.isNotEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No students match this search and academic year.'),
          ),
        ..._visibleStudents.map((s) {
          final roll = (s['roll_no'] ?? '').toString();
          final name = (s['name'] ?? s['student_name'] ?? 'Student').toString();
          final saved = _savedAttendance.containsKey(roll);
          final request = _requestFor(roll);
          final pending = request?['status'] == 'Pending' || _overallAttendanceRequest?['status'] == 'Pending';
          final approved = request?['status'] == 'Approved' || _overallAttendanceApproved;
          return Card(color: AppColors.surface, elevation: 0, margin: const EdgeInsets.only(bottom: 8), child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700))),
                if (saved) Chip(
                  label: Text(_isAdmin ? 'Saved' : pending ? 'Request Pending' : approved ? 'Edit Approved' : 'Saved • Locked'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: pending ? Colors.orange.shade50 : Colors.green.shade50,
                ),
              ]),
              Text('Roll No: $roll'),
              const SizedBox(height: 8),
              if (saved && (approved || _isAdmin))
                _attendanceStatusRadios(
                  _editDrafts[roll] ?? _savedAttendance[roll] ?? 'Present',
                  (value) => setState(() => _editDrafts[roll] = value),
                )
              else if (saved)
                Text('Saved attendance: ' + (_savedAttendance[roll] ?? ''), style: const TextStyle(fontWeight: FontWeight.w700))
              else
                _attendanceStatusRadios(
                  _attendance[roll] ?? 'Present',
                  (value) => setState(() => _attendance[roll] = value),
                ),
              if (saved && _attendanceAuditByRoll[roll] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Entered/updated by: ' +
                    (_attendanceAuditByRoll[roll]!['edited_by_name'] ?? _attendanceAuditByRoll[roll]!['updated_by_name'] ?? '-').toString() +
                    '  •  Date: ' +
                    (DateTime.tryParse((_attendanceAuditByRoll[roll]!['edited_at'] ?? _attendanceAuditByRoll[roll]!['marked_at'] ?? '').toString())?.toLocal().toString().split('.').first ?? '-'),
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ),
              if (saved && pending && !_isAdmin) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Your edit request is waiting for admin approval.', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.w600))),
              if (saved && !_isAdmin) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, children: [
                if (!approved) OutlinedButton.icon(
                  onPressed: _busyRoll == roll || pending ? null : () => _requestAttendanceEdit(s),
                  icon: const Icon(Icons.lock_open),
                  label: Text(_busyRoll == roll ? 'Sending...' : pending ? 'Request pending' : 'Request edit'),
                ),
                if (approved && !_overallAttendanceApproved) FilledButton(
                  onPressed: _busyRoll == roll ? null : () => _applyApprovedAttendanceEdit(s),
                  child: Text(_busyRoll == roll ? 'Saving...' : 'Save approved edit'),
                ),
              ])),
            ]),
          ));
        }),
        if (_isAdmin && _editDrafts.entries.any((entry) =>
            _savedAttendance.containsKey(entry.key) &&
            entry.value != _savedAttendance[entry.key]))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FilledButton.icon(
              onPressed: _saving ? null : _saveAdminAttendanceEdits,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18,
                      child: AppLoader(strokeWidth: 2))
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving changes...' : 'Save attendance changes'),
            ),
          ),
        if (_visibleStudents.any((s) => !_savedAttendance.containsKey((s['roll_no'] ?? '').toString())))
          FilledButton.icon(onPressed: _saving ? null : () => _save(), icon: _saving ? const SizedBox(width: 18, height: 18, child: AppLoader(strokeWidth: 2)) : const Icon(Icons.save_outlined), label: Text(_saving ? 'Saving...' : 'Save new attendance')),
        if (_actionMessage != null) Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _actionIsError ? Colors.red.shade50 : Colors.green.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _actionIsError ? Colors.red.shade200 : Colors.green.shade200),
            ),
            child: Text(_actionMessage!, style: TextStyle(color: _actionIsError ? Colors.red.shade800 : Colors.green.shade800)),
          ),
        ),
      ])),
    );
  }
}
