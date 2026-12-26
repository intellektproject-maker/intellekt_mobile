import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';

import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';

class TestBatchPostedTestsScreen extends StatefulWidget {
  final String facultyId;
  const TestBatchPostedTestsScreen({super.key, required this.facultyId});

  @override
  State<TestBatchPostedTestsScreen> createState() => _TestBatchPostedTestsScreenState();
}

class _TestBatchPostedTestsScreenState extends State<TestBatchPostedTestsScreen> {
  final ApiClient _api = ApiClient();
  List<Map<String, dynamic>> _tests = [];
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _series = [];
  String? _selectedClass;
  String? _selectedSubject;
  String? _selectedSeries;
  String _testCodeQuery = '';
  TextEditingController? _autocompleteController;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _message;

  String get _facultyId => widget.facultyId.trim().toUpperCase();
  bool get _isAdmin => const {'IG001', 'IG002'}.contains(_facultyId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _date(dynamic value) => value == null ? '' : value.toString().substring(0, 10);
  String _displayDate(dynamic value) {
    final parsed = DateTime.tryParse(_date(value));
    return parsed == null ? '-' : '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _api.get('/test-batch/tests', queryParameters: {'adminId': _facultyId}),
        _api.get('/test-batch/series', queryParameters: {'adminId': _facultyId}),
        if (!_isAdmin) _api.get('/test-batch/record-edit-requests/mine', queryParameters: {'facultyId': _facultyId}),
      ]);
      final testsData = results[0].data;
      final seriesData = results[1].data;
      final requestsData = !_isAdmin ? results[2].data : null;
      if (!mounted) return;
      setState(() {
        _tests = testsData is Map && testsData['tests'] is List
            ? (testsData['tests'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : [];
        _series = seriesData is Map && seriesData['series'] is List
            ? (seriesData['series'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : [];
        _requests = requestsData is List
            ? requestsData.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).where((e) => ['schedule', 'delete_test'].contains(e['record_type'])).toList()
            : [];
      });
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _errorText(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['error'] != null) {
        return data['error'].toString();
      }
      if (error.response?.statusCode == 409) {
        return 'An edit request for this test is already pending or approved. Please wait for the admin decision.';
      }
      if (error.response?.statusCode == 404) {
        return 'The requested Test Batch service endpoint was not found. Please contact the administrator.';
      }
    }
    return readableError(error);
  }

  String _classOf(Map<String, dynamic> test) =>
      (test['class_name'] ?? test['class'] ?? '').toString().trim();

  List<String> get _availableClasses => _tests
      .map(_classOf).where((value) => value.isNotEmpty).toSet().toList()
    ..sort();

  List<String> get _availableSubjects => const ['Mathematics', 'Physics'];

  List<String> get _availableSeries => _tests
      .map((test) => (test['test_series_name'] ?? '').toString().trim())
      .where((value) => value.isNotEmpty).toSet().toList()
    ..sort();

  List<String> get _availableTestCodes => _tests
      .map((test) => (test['test_code'] ?? '').toString().trim())
      .where((value) => value.isNotEmpty).toSet().toList()
    ..sort();

  List<Map<String, dynamic>> get _filteredTests => _tests.where((test) {
    final className = _classOf(test);
    final subject = (test['subject_name'] ?? '').toString().trim();
    final series = (test['test_series_name'] ?? '').toString().trim();
    final code = (test['test_code'] ?? '').toString().toLowerCase();
    return (_selectedClass == null || className == _selectedClass) &&
        (_selectedSubject == null || subject == _selectedSubject) &&
        (_selectedSeries == null || series == _selectedSeries) &&
        (_testCodeQuery.isEmpty || code.contains(_testCodeQuery.toLowerCase()));
  }).toList();

  void _clearFilters() {
    setState(() {
      _selectedClass = null;
      _selectedSubject = null;
      _selectedSeries = null;
      _testCodeQuery = '';
      _autocompleteController?.clear();
    });
  }

  Map<String, dynamic>? _requestFor(Map<String, dynamic> test, {String recordType = 'schedule'}) {
    final key = 'TEST:${test['id']}'.toUpperCase();
    final matches = _requests.where((request) =>
      (request['roll_no'] ?? '').toString().trim().toUpperCase() == key &&
      request['record_type'] == recordType
    ).toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) {
      final aDate = DateTime.tryParse((a['created_at'] ?? '').toString()) ?? DateTime(1970);
      final bDate = DateTime.tryParse((b['created_at'] ?? '').toString()) ?? DateTime(1970);
      return bDate.compareTo(aDate);
    });
    return matches.first;
  }

  Future<void> _deleteTest(Map<String, dynamic> test) async {
    final testCode = (test['test_code'] ?? 'this test').toString();
    FocusManager.instance.primaryFocus?.unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Posted Test?'),
        content: Text(_isAdmin
            ? 'Are you sure you want to permanently delete $testCode?'
            : 'Send a deletion request for $testCode to IG001/IG002 for approval?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade800),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_isAdmin ? 'Delete Test' : 'Request Deletion'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      if (_isAdmin) {
        await _api.delete('/test-batch/tests/${test['id']}', data: {'adminId': _facultyId});
        if (mounted) setState(() => _message = 'Test $testCode deleted successfully.');
      } else {
        final response = await _api.post('/test-batch/record-edit-requests/delete-test', data: {
          'facultyId': _facultyId,
          'test_id': test['id'],
        });
        if (mounted) setState(() => _message = response.data is Map
            ? (response.data['message'] ?? 'Deletion request sent to IG001/IG002.').toString()
            : 'Deletion request sent to IG001/IG002.');
      }
      await _load();
      // Reloading rebuilds the Test Code box empty; clear the search too so
      // the list is not filtered by text the box no longer shows.
      _autocompleteController?.clear();
      if (mounted) setState(() => _testCodeQuery = '');
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _requestEdit(Map<String, dynamic> test) async {
    final request = _requestFor(test, recordType: 'schedule');
    if (request?['status'] == 'Pending') {
      setState(() => _message = 'A schedule edit request is pending admin approval.');
      return;
    }
    if (request?['status'] == 'Approved') {
      await _editTest(test, approvedRequestId: request?['id']);
      return;
    }
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final response = await _api.post('/test-batch/record-edit-requests/schedule', data: {
        'facultyId': _facultyId,
        'test_id': test['id'],
      });
      setState(() => _message = response.data is Map
          ? (response.data['message'] ?? 'Edit request sent to admin.').toString()
          : 'Edit request sent to admin.');
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editTest(Map<String, dynamic> test, {dynamic approvedRequestId}) async {
    final controllers = <String, TextEditingController>{
      'test_code': TextEditingController(text: (test['test_code'] ?? '').toString()),
      'subject_name': TextEditingController(text: (test['subject_name'] ?? '').toString()),
      'duration_minutes': TextEditingController(text: (test['duration_minutes'] ?? '').toString()),
      'total_marks': TextEditingController(text: (test['total_marks'] ?? '').toString()),
      'portion': TextEditingController(text: (test['portion'] ?? '').toString()),
      'chapter': TextEditingController(text: (test['chapter'] ?? '').toString()),
    };
    String? seriesId = (test['test_series_id'] ?? '').toString();
    final dates = <String, DateTime?>{
      'application_open_date': DateTime.tryParse(_date(test['application_open_date'])),
      'application_close_date': DateTime.tryParse(_date(test['application_close_date'])),
      'writing_close_date': DateTime.tryParse(_date(test['writing_close_date'])),
    };
    String? validation;
    FocusManager.instance.primaryFocus?.unfocus();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Edit Posted Test'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                    value: _series.any((e) => e['id'].toString() == seriesId) ? seriesId : null,
                    decoration: const InputDecoration(labelText: 'Test Series'),
                    items: _series.map((e) => DropdownMenuItem(value: e['id'].toString(), child: Text((e['name'] ?? 'Series').toString()))).toList(),
                    onChanged: (v) => refresh(() => seriesId = v),
                  ),
                  ...controllers.entries.map((entry) => Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: TextField(
                      controller: entry.value,
                      keyboardType: {'duration_minutes', 'total_marks'}.contains(entry.key) ? TextInputType.number : TextInputType.text,
                      decoration: InputDecoration(labelText: {
                        'test_code': 'Test Code',
                        'subject_name': 'Subject',
                        'duration_minutes': 'Duration (minutes)',
                        'total_marks': 'Total Marks',
                        'portion': 'Portion',
                        'chapter': 'Chapter',
                      }[entry.key]),
                    ),
                  )),
                  ...dates.keys.map((key) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final initial = dates[key] ?? DateTime.now();
                        FocusManager.instance.primaryFocus?.unfocus();
                        final picked = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2020), lastDate: DateTime(2100));
                        if (picked != null) refresh(() => dates[key] = picked);
                      },
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text('${{
                        'test_date': 'Test Date',
                        'writing_date': 'Writing Date',
                        'application_open_date': 'Registration Open Date',
                        'application_close_date': 'Registration Closing Date',
                        'writing_close_date': 'Writing Close Date',
                      }[key]}: ${_displayDate(dates[key] == null ? null : dates[key]!.toIso8601String())}'),
                    ),
                  )),
                  if (validation != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(validation!, style: const TextStyle(color: Colors.red))),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () {
              // Portion and chapter are optional, as when the test is posted.
              const optional = {'portion', 'chapter'};
              if (seriesId == null || controllers.entries.any((e) => !optional.contains(e.key) && e.value.text.trim().isEmpty) ||
                  int.tryParse(controllers['duration_minutes']!.text) == null ||
                  double.tryParse(controllers['total_marks']!.text) == null ||
                  dates['application_open_date'] == null || dates['application_close_date'] == null || dates['writing_close_date'] == null) {
                refresh(() => validation = 'Complete the required fields and dates.');
                return;
              }
              if (dates['application_close_date']!.isBefore(dates['application_open_date']!) ||
                  !dates['writing_close_date']!.isAfter(dates['application_close_date']!)) {
                refresh(() => validation = 'Registration closing date must be after open date and before writing close date.');
                return;
              }
              Navigator.pop(dialogContext, true);
            }, child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved == true) {
      final payload = {
        'adminId': _facultyId,
        'test_code': controllers['test_code']!.text.trim().toUpperCase(),
        'test_series_id': int.tryParse(seriesId!),
        'subject_name': controllers['subject_name']!.text.trim(),
        // Preserve scheduling fields unchanged; they are not editable here.
        'test_date': test['test_date'],
        'writing_date': test['writing_date'],
        'slot_start': test['slot_start'],
        'slot_end': test['slot_end'],
        'duration_minutes': int.parse(controllers['duration_minutes']!.text),
        'total_marks': double.parse(controllers['total_marks']!.text),
        'portion': controllers['portion']!.text.trim(),
        'chapter': controllers['chapter']!.text.trim(),
        'application_open_date': _date(dates['application_open_date']!.toIso8601String()),
        'application_close_date': _date(dates['application_close_date']!.toIso8601String()),
        'writing_close_date': _date(dates['writing_close_date']!.toIso8601String()),
        'status': test['status'] ?? 'Scheduled',
      };
      try {
        setState(() { _saving = true; _error = null; _message = null; });
        if (approvedRequestId != null) {
          await _api.post('/test-batch/record-edit-requests/$approvedRequestId/apply', data: {'facultyId': _facultyId, 'schedule': payload});
        } else {
          await _api.put('/test-batch/tests/${test['id']}', data: payload);
        }
        if (mounted) setState(() => _message = 'Test schedule updated successfully.');
        await _load();
      } catch (e) {
        if (mounted) setState(() => _error = _errorText(e));
        if (e is DioException && e.response?.statusCode == 409) {
          await _load();
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    for (final c in controllers.values) { c.dispose(); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: GradientAppBar(
      title: const Text('Already Posted Tests'),
      foregroundColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))],
    ),
    body: PageReveal(child: _loading
        ? const Center(child: AppLoader())
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null) _notice(_error!, true),
                if (_message != null) _notice(_message!, false),
                if (_tests.isNotEmpty) ...[
                  RevealCard(
                    margin: const EdgeInsets.only(bottom: 14),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text('Filter Tests', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.primary)),
                              ),
                              TextButton.icon(
                                onPressed: _clearFilters,
                                icon: const Icon(Icons.clear_all),
                                label: const Text('Clear'),
                              ),
                            ],
                          ),
                          if (_availableClasses.isNotEmpty)
                            DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                              value: _selectedClass,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Class'),
                              items: [
                                const DropdownMenuItem<String>(value: null, child: Text('All Classes')),
                                ..._availableClasses.map((value) => DropdownMenuItem(value: value, child: Text(value))),
                              ],
                              onChanged: (value) => setState(() => _selectedClass = value),
                            ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                            value: _selectedSubject,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Subject'),
                            items: [
                              const DropdownMenuItem<String>(value: null, child: Text('All Subjects')),
                              ..._availableSubjects.map((value) => DropdownMenuItem(value: value, child: Text(value))),
                            ],
                            onChanged: (value) => setState(() => _selectedSubject = value),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                            value: _selectedSeries,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Test Series'),
                            items: [
                              const DropdownMenuItem<String>(value: null, child: Text('All Test Series')),
                              ..._availableSeries.map((value) => DropdownMenuItem(value: value, child: Text(value))),
                            ],
                            onChanged: (value) => setState(() => _selectedSeries = value),
                          ),
                          const SizedBox(height: 8),
                          Autocomplete<String>(
                            // The box is rebuilt after a reload (e.g. after Edit): show the
                            // filter that is still applied instead of an empty box.
                            initialValue: TextEditingValue(text: _testCodeQuery),
                            optionsBuilder: (textEditingValue) {
                              final query = textEditingValue.text.trim().toLowerCase();
                              if (query.isEmpty) return const Iterable<String>.empty();
                              return _availableTestCodes.where((code) => code.toLowerCase().contains(query));
                            },
                            onSelected: (value) => setState(() {
                              _autocompleteController?.text = value;
                              _testCodeQuery = value;
                            }),
                            fieldViewBuilder: (context, controller, focusNode, onSubmit) {
                              _autocompleteController = controller;
                              return TextField(
                                controller: controller,
                                focusNode: focusNode,
                                onChanged: (value) => setState(() => _testCodeQuery = value.trim()),
                                decoration: InputDecoration(
                                  labelText: 'Test Code',
                                  hintText: 'Type to find available test codes',
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: controller.text.isEmpty
                                      ? null
                                      : IconButton(
                                          onPressed: () {
                                            controller.clear();
                                            setState(() => _testCodeQuery = '');
                                          },
                                          icon: const Icon(Icons.close),
                                        ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('${_filteredTests.length} tests found', style: const TextStyle(color: Colors.grey)),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_filteredTests.isEmpty)
                  const RevealCard(child: ListTile(title: Text('No matching tests found.'))),
                ..._filteredTests.map((test) {
                  final request = _isAdmin ? null : _requestFor(test, recordType: 'schedule');
                  final deleteRequest = _isAdmin ? null : _requestFor(test, recordType: 'delete_test');
                  final pending = request?['status'] == 'Pending';
                  final approved = request?['status'] == 'Approved';
                  return RevealCard(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text((test['test_code'] ?? '').toString(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primary)),
                        const SizedBox(height: 6),
                        Text('${test['subject_name'] ?? '-'} · ${test['test_series_name'] ?? 'Test Series'}'),
                        Text('Test date: ${_displayDate(test['test_date'])}'),
                        Text('Writing date: ${_displayDate(test['writing_date'])}'),
                        Text('Registration closes: ${_displayDate(test['application_close_date'])}'),
                        Text('Marks: ${test['total_marks'] ?? '-'} · Duration: ${test['duration_minutes'] ?? '-'} min'),
                        Text('Status: ${test['status'] ?? '-'}'),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: _isAdmin
                              ? FilledButton.icon(onPressed: _saving ? null : () => _editTest(test), icon: const Icon(Icons.edit_outlined), label: const Text('Edit Test'))
                              : pending
                                  ? const OutlinedButton(onPressed: null, child: Text('Edit Request Pending — Await Approval'))
                                  : FilledButton.icon(onPressed: _saving ? null : () => _requestEdit(test), icon: const Icon(Icons.edit_note_outlined), label: Text(approved ? 'Edit Schedule' : 'Request Edit')),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _saving || (!_isAdmin && deleteRequest?['status'] == 'Pending')
                                ? null
                                : () => _deleteTest(test),
                            icon: Icon(Icons.delete_outline, color: Colors.red.shade800),
                            label: Text(_isAdmin
                                ? 'Delete Test'
                                : deleteRequest?['status'] == 'Pending'
                                    ? 'Delete Request Pending — Await Approval'
                                    : 'Request Delete Permission'),
                            style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade800),
                          ),
                        ),
                      ]),
                    ),
                  );
                }),
              ],
            ),
          )),
  );
}

Widget _notice(String text, bool error) => Container(
  margin: const EdgeInsets.symmetric(vertical: 8),
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: error ? Colors.red.shade50 : Colors.green.shade50,
    borderRadius: BorderRadius.circular(10),
  ),
  child: Text(text, style: TextStyle(color: error ? Colors.red.shade800 : Colors.green.shade800)),
);
