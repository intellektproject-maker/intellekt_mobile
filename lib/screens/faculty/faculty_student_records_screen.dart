import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';
import '../../widgets/academic_year_range_filter.dart';
import 'faculty_manage_attendance_screen.dart';

class FacultyStudentRecordsScreen extends StatefulWidget {
  final String facultyId;
  const FacultyStudentRecordsScreen({super.key, required this.facultyId});
  @override
  State<FacultyStudentRecordsScreen> createState() => _FacultyStudentRecordsScreenState();
}

class _FacultyStudentRecordsScreenState extends State<FacultyStudentRecordsScreen> {
  final _api = ApiClient();
  final _search = TextEditingController();
  List<Map<String, dynamic>> _classes = [], _students = [];
  String? _classKey;
  String _academicYearFrom = '', _academicYearTo = '';
  List<Map<String, dynamic>> get _visibleStudents => filterStudentsByAcademicYear(_students, fromYear: _academicYearFrom, toYear: _academicYearTo);
  bool _loadingClasses = true, _loadingStudents = false;
  String? _error;
  @override
  void initState() { super.initState(); _loadClasses(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _loadClasses() async {
    try {
      final res = await _api.get('/classes');
      _classes = res.data is List ? (res.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
    } catch (e) { _error = readableError(e); }
    finally { if (mounted) setState(() => _loadingClasses = false); }
  }

  Future<void> _loadStudents() async {
    if (_classKey == null) return;
    final parts = _classKey!.split('||');
    setState(() { _loadingStudents = true; _error = null; });
    try {
      final res = await _api.get('/student-records', queryParameters: {'className': parts.length > 1 ? parts[1] : '', 'board': parts.first});
      if (res.data is! List) throw Exception('Unexpected student records response.');
      _students = (res.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) { _error = readableError(e); }
    finally { if (mounted) setState(() => _loadingStudents = false); }
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final visible = _visibleStudents.where((s) => '${s['name'] ?? s['student_name'] ?? ''} ${s['roll_no'] ?? ''}'.toLowerCase().contains(query)).toList();
    return DefaultTabController(
      length: 2,
      child: Scaffold(backgroundColor: AppColors.background,
        appBar: GradientAppBar(
          title: const Text('Student Records'),
          foregroundColor: AppColors.primary,
          backgroundColor: AppColors.surface,
          actions: [IconButton(onPressed: _loadStudents, icon: const Icon(Icons.refresh))],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Student Records'),
              Tab(text: 'Attendance Report'),
            ],
          ),
        ),
        body: PageReveal(child: TabBarView(children: [
          ListView(padding: const EdgeInsets.all(16), children: [
        RevealCard(color: AppColors.surface, elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          if (_loadingClasses) const LinearProgressIndicator(),
          DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, value: _classKey, isExpanded: true, decoration: const InputDecoration(labelText: 'Select class', border: OutlineInputBorder()),
            items: _classes.map((c) { final b = (c['board'] ?? '').toString(); final cl = (c['class'] ?? c['class_name'] ?? '').toString(); return DropdownMenuItem(value: '$b||$cl', child: Text('$b-$cl')); }).toList(),
            onChanged: (v) { setState(() { _classKey = v; _students = []; }); if (v != null) _loadStudents(); }),
          const SizedBox(height: 12),
          if (_students.isNotEmpty) AcademicYearRangeFilter(
            students: _students,
            fromYear: _academicYearFrom,
            toYear: _academicYearTo,
            onFromChanged: (value) => setState(() => _academicYearFrom = value ?? ''),
            onToChanged: (value) => setState(() => _academicYearTo = value ?? ''),
          ),
          const SizedBox(height: 10),
          TextField(controller: _search, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Search by name or roll number', prefixIcon: Icon(Icons.search), border: OutlineInputBorder())),
        ]))),
        if (_error != null) ErrorNotice(_error!, title: 'Could not load records', margin: const EdgeInsets.only(bottom: 12)),
        if (_loadingStudents) const Padding(padding: EdgeInsets.all(24), child: Center(child: AppLoader())),
        if (!_loadingStudents && _students.isEmpty) const RevealCard(child: ListTile(title: Text('Select a class to view student records.'))),
        ...visible.map((s) => RevealCard(color: AppColors.surface, elevation: 0, child: ListTile(
          title: Text((s['name'] ?? s['student_name'] ?? 'Student').toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('Roll No: ${s['roll_no'] ?? '-'} • Phone: ${s['phone'] ?? '-'}'),

        ))),
          ]),
          FacultyManageAttendanceScreen(facultyId: widget.facultyId, embedded: true),
        ])),
      ),
    );
  }
}