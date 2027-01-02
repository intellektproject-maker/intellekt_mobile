import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:intellekt_mobile/core/constants/colors.dart';
import '../../services/student/date_change_request_service.dart';

class DateChangeRequestTrackingScreen extends StatefulWidget {
  final String adminId;
  const DateChangeRequestTrackingScreen({super.key, required this.adminId});
  @override
  State<DateChangeRequestTrackingScreen> createState() => _DateChangeRequestTrackingScreenState();
}

class _DateChangeRequestTrackingScreenState extends State<DateChangeRequestTrackingScreen> {
  final _name = TextEditingController();
  List<Map<String, dynamic>> _classBoardOptions = [];
  String? _selectedClass;
  String? _selectedBoard;
  List<Map<String, dynamic>> _subjects = [];
  List<Map<String, dynamic>> _students = [];
  int? _subjectId;
  bool _loading = false, _searching = false, _nameMode = true;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() { super.initState(); _loadFilterOptions(); }
  @override
  void dispose() { _name.dispose(); super.dispose(); }

  Future<void> _loadFilterOptions() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        DateChangeRequestService.getSubjects(widget.adminId),
        DateChangeRequestService.getClasses(),
      ]);
      if (!mounted) return;
      setState(() {
        _subjects = results[0];
        _subjectId = _subjects.isEmpty ? null : int.tryParse(_subjects.first['subject_id'].toString());
        _classBoardOptions = results[1];
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error = readableError(e);
        _loading = false;
      });
    }
  }

  Future<void> _search() async {
    if (_subjectId == null) { setState(() => _error = 'Select a subject.'); return; }
    if (_nameMode && _name.text.trim().isEmpty) { setState(() => _error = 'Enter a student name.'); return; }
    if (!_nameMode && (_selectedClass == null || _selectedBoard == null)) { setState(() => _error = 'Select class and board.'); return; }
    setState(() { _searching = true; _error = null; _students = []; });
    try {
      final rows = await DateChangeRequestService.searchStudents(
        adminId: widget.adminId, subjectId: _subjectId!,
        name: _nameMode ? _name.text : null,
        studentClass: _nameMode ? null : _selectedClass,
        board: _nameMode ? null : _selectedBoard,
      );
      if (mounted) setState(() => _students = rows);
    } catch (e) { if (mounted) setState(() => _error = readableError(e)); }
    finally { if (mounted) setState(() => _searching = false); }
  }

  Future<void> _increment(Map<String, dynamic> student) async {
    final roll = student['roll_no'].toString();
    if (_busy.contains(roll)) return;
    setState(() => _busy.add(roll));
    try {
      final result = await DateChangeRequestService.increment(adminId: widget.adminId, rollNo: roll);
      if (!mounted) return;
      setState(() => student['request_count'] = result['request_count']);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Count updated for ${student['name']}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(readableError(e))));
    } finally { if (mounted) setState(() => _busy.remove(roll)); }
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF000153);
    return Scaffold(
      appBar: GradientAppBar(title: const Text('Date Change Requests'), backgroundColor: AppColors.surface, foregroundColor: AppColors.primary),
      body: PageReveal(child: _loading ? const Center(child: AppLoader()) : ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('Find Regular Student', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: primary)),
          const SizedBox(height: 14),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: true, label: Text('Name + Subject')), ButtonSegment(value: false, label: Text('Class + Board'))],
            selected: {_nameMode},
            onSelectionChanged: (v) => setState(() { _nameMode = v.first; _students = []; _error = null; }),
          ),
          const SizedBox(height: 12),
          if (_nameMode) TextField(controller: _name, decoration: const InputDecoration(labelText: 'Student Name', border: OutlineInputBorder()))
          else ...[
            DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
              value: _selectedClass,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Class', border: OutlineInputBorder()),
              items: _classBoardOptions
                  .map((row) => row['class']?.toString().trim() ?? '')
                  .where((value) => value.isNotEmpty)
                  .toSet()
                  .toList()
                  .map((value) => DropdownMenuItem<String>(value: value, child: Text(value)))
                  .toList(),
              onChanged: (value) => setState(() {
                _selectedClass = value;
                final availableBoards = _classBoardOptions
                    .where((row) => row['class']?.toString().trim() == value)
                    .map((row) => row['board']?.toString().trim() ?? '')
                    .where((board) => board.isNotEmpty)
                    .toSet();
                if (!availableBoards.contains(_selectedBoard)) _selectedBoard = null;
                _students = [];
              }),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
              value: _selectedBoard,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Board', border: OutlineInputBorder()),
              items: _classBoardOptions
                  .where((row) => _selectedClass == null || row['class']?.toString().trim() == _selectedClass)
                  .map((row) => row['board']?.toString().trim() ?? '')
                  .where((value) => value.isNotEmpty)
                  .fold<Map<String, String>>({}, (unique, value) {
                    final normalized = value.toLowerCase().replaceAll(RegExp(r'\\s+'), '').replaceAll('_', '').replaceAll('-', '');
                    final displayValue = normalized == 'stateboard' ? 'Stateboard' : value;
                    unique.putIfAbsent(normalized, () => displayValue);
                    return unique;
                  })
                  .values
                  .map((value) => DropdownMenuItem<String>(value: value, child: Text(value)))
                  .toList(),
              onChanged: (value) => setState(() { _selectedBoard = value; _students = []; }),
            ),
          ],
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
            value: _subjectId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Subject', border: OutlineInputBorder()),
            items: _subjects.map((s) => DropdownMenuItem<int>(
              value: int.tryParse(s['subject_id'].toString()), child: Text(s['subject_name'].toString()),
            )).where((e) => e.value != null).toList(),
            onChanged: (v) => setState(() => _subjectId = v),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _searching ? null : _search, child: _searching ? const SizedBox(height: 18, width: 18, child: AppLoader(strokeWidth: 2, color: Colors.white)) : const Text('Search Students')),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: ErrorNotice(_error!)),
          const SizedBox(height: 16),
          if (_students.isEmpty && !_searching && _error == null) const Text('Search for a student to view their request count.'),
          ..._students.map((s) {
            final roll = s['roll_no'].toString(); final busy = _busy.contains(roll);
            return RevealCard(margin: const EdgeInsets.only(bottom: 12), child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s['name']?.toString() ?? '-', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 5),
                Text('Roll: $roll  |  Class: ${s['class']}  |  Board: ${s['board']}'),
                Text('Subject: ${s['subject_name']}'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text('Requests recorded: ${s['request_count'] ?? 0}', style: const TextStyle(color: primary, fontWeight: FontWeight.w700))),
                  FilledButton.icon(onPressed: busy ? null : () => _increment(s),
                    icon: busy ? const SizedBox(width: 16, height: 16, child: AppLoader(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.add),
                    label: const Text('Increment')),
                ]),
              ]),
            ));
          }),
        ],
      )),
    );
  }
}
