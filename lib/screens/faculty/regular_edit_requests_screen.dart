import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/api/api_client.dart';
import '../../core/constants/colors.dart';

class RegularEditRequestsScreen extends StatefulWidget {
  final String userId;
  const RegularEditRequestsScreen({super.key, required this.userId});

  @override
  State<RegularEditRequestsScreen> createState() => _RegularEditRequestsScreenState();
}

class _RegularEditRequestsScreenState extends State<RegularEditRequestsScreen> {
  final ApiClient _api = ApiClient();
  final _roll = TextEditingController();
  final _testCode = TextEditingController();
  final _subjectId = TextEditingController(text: '1');
  final _attendanceDate = TextEditingController();
  String _recordType = 'marks';
  String _recordScope = 'regular';
  final _subjectName = TextEditingController();
  String _attendanceValue = 'Present';
  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _actionMessage;
  bool _actionIsError = false;

  String _formatAttendanceDate(dynamic value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return '-';

    // Attendance dates are calendar dates, not instants. Read the YYYY-MM-DD
    // portion directly so timezone conversion cannot move the date.
    final datePart = raw.length >= 10 ? raw.substring(0, 10) : raw;
    final parsed = DateTime.tryParse(datePart);
    if (parsed == null) return raw;
    return DateFormat('dd MMM yyyy').format(
      DateTime(parsed.year, parsed.month, parsed.day),
    );
  }

  String get _id => widget.userId.trim().toUpperCase();
  bool get _isAdmin => _id == 'IG001' || _id == 'IG002';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _roll.dispose();
    _testCode.dispose();
    _subjectId.dispose();
    _attendanceDate.dispose();
    _subjectName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      // Keep Regular Student and Test Batch requests together in this one screen.
      final responses = await Future.wait([
        _api.get(
          _isAdmin ? '/record-edit-requests' : '/record-edit-requests/approved',
          queryParameters: _isAdmin ? {'adminId': _id} : {'facultyId': _id},
        ),
        _api.get(
          _isAdmin
              ? '/test-batch/record-edit-requests'
              : '/test-batch/record-edit-requests/approved',
          queryParameters: _isAdmin ? {'adminId': _id} : {'facultyId': _id},
        ),
      ]);
      List<Map<String, dynamic>> rows(dynamic data, String source) {
        if (data is! List) return [];
        return data
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e)..['_source'] = source)
            .where((r) => r['status'] != 'Applied')
            .toList();
      }
      _requests = [
        ...rows(responses[0].data, 'regular'),
        ...rows(responses[1].data, 'test_batch'),
      ];
      _requests.sort((a, b) {
        if (_isAdmin) {
          final pendingOrder = (a['status'] == 'Pending' ? 0 : 1) -
              (b['status'] == 'Pending' ? 0 : 1);
          if (pendingOrder != 0) return pendingOrder;
        }
        return DateTime.tryParse((b['created_at'] ?? '').toString())
                ?.compareTo(DateTime.tryParse((a['created_at'] ?? '').toString()) ?? DateTime.fromMillisecondsSinceEpoch(0)) ??
            0;
      });
    } catch (e) {
      _error = readableError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitRequest() async {
    if (!_isAdmin) return;
    final roll = _roll.text.trim();
    final testCode = _testCode.text.trim();
    final subjectName = _subjectName.text.trim();
    final subjectId = int.tryParse(_subjectId.text.trim());
    if (roll.isEmpty || (_recordType == 'marks' && testCode.isEmpty) ||
        (_recordType == 'attendance' && (_attendanceDate.text.trim().isEmpty ||
         (_recordScope == 'regular' && (subjectId == null || subjectId <= 0))))) {
      setState(() { _actionMessage = 'Fill in the student roll number and all record details.'; _actionIsError = true; });
      return;
    }
    setState(() => _saving = true);
    try {
      final isTestBatch = _recordScope == 'test_batch';
      await _api.post(isTestBatch ? '/test-batch/record-edit-requests' : '/record-edit-requests', data: {
        'facultyId': _id, 'recordType': _recordType, 'roll_no': roll,
        if (_recordType == 'marks') 'test_code': testCode,
        if (_recordType == 'attendance' && !isTestBatch) 'subject_id': subjectId,
        if (_recordType == 'attendance' && isTestBatch && subjectName.isNotEmpty) 'subject_name': subjectName,
        if (_recordType == 'attendance') 'attendance_date': _attendanceDate.text.trim(),
        'requested_value': _recordType == 'marks' ? '0' : _attendanceValue,
      });
      if (!mounted) return;
      _roll.clear(); _testCode.clear(); _attendanceDate.clear(); _subjectName.clear();
      setState(() { _actionMessage = '${isTestBatch ? 'Test Batch' : 'Regular Student'} edit approval request sent.'; _actionIsError = false; });
      await _load();
    } catch (e) {
      if (mounted) setState(() { _actionMessage = readableError(e); _actionIsError = true; });
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _review(Map<String, dynamic> request, String decision) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(decision == 'approve' ? 'Approve edit request?' : 'Reject edit request?'),
        content: Text('Request #${request['id']} for ${request['student_name'] ?? request['roll_no']}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(decision == 'approve' ? 'Approve' : 'Reject')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final source = request['_source'] == 'test_batch' ? 'test-batch/record-edit-requests' : 'record-edit-requests';
      final response = await _api.put('/$source/${request['id']}/review', data: {'adminId': _id, 'decision': decision});
      final responseData = response.data;
      final updatedRequest = responseData is Map && responseData['request'] is Map
          ? Map<String, dynamic>.from(responseData['request'] as Map)
          : <String, dynamic>{};
      final returnedStatus = (updatedRequest['status'] ?? (decision == 'approve' ? 'Approved' : 'Declined')).toString();
      if (!mounted) return;
      setState(() {
        final index = _requests.indexWhere((item) =>
          item['_source'] == request['_source'] && item['id'].toString() == request['id'].toString()
        );
        if (index >= 0) {
          _requests[index] = {..._requests[index], ...updatedRequest, '_source': request['_source'], 'status': returnedStatus};
        }
        _actionMessage = responseData is Map ? (responseData['message'] ?? 'Request $returnedStatus.').toString() : 'Request $returnedStatus.';
        _actionIsError = false;
      });
      // Keep the server-confirmed status in the card. Do not immediately
      // overwrite it with a second list request that may hit a stale replica.
    } catch (e) {
      if (mounted) setState(() { _actionMessage = readableError(e); _actionIsError = true; });
    }
  }

  Future<void> _apply(Map<String, dynamic> request) async {
    final type = (request['record_type'] ?? '').toString();
    final controller = TextEditingController();
    FocusManager.instance.primaryFocus?.unfocus();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit approved field'),
        content: TextField(
          controller: controller,
          keyboardType: type == 'marks' ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          decoration: InputDecoration(
            labelText: type == 'marks' ? 'New marks (or A)' : 'New attendance status',
            hintText: type == 'marks' ? 'Enter marks or A' : 'Present or Absent',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.trim().isEmpty) return;
    try {
      final source = request['_source'] == 'test_batch' ? 'test-batch/record-edit-requests' : 'record-edit-requests';
      await _api.post('/$source/${request['id']}/apply', data: {
        'facultyId': _id,
        'newValue': value.trim(),
      });
      if (mounted) setState(() { _actionMessage = 'Approved edit saved successfully.'; _actionIsError = false; });
      await _load();
    } catch (e) {
      if (mounted) setState(() { _actionMessage = readableError(e); _actionIsError = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        title: const Text('Edit Requests'),
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
      ),
      body: PageReveal(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (false)
            RevealCard(
              color: AppColors.surface,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Request permission to edit a record', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primary)),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                      value: _recordScope,
                      decoration: const InputDecoration(labelText: 'Student batch', border: OutlineInputBorder()),
                      items: const [DropdownMenuItem(value: 'regular', child: Text('Regular Student')), DropdownMenuItem(value: 'test_batch', child: Text('Test Batch'))],
                      onChanged: (v) => setState(() => _recordScope = v ?? 'regular'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
                      value: _recordType,
                      decoration: const InputDecoration(labelText: 'Record type', border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'marks', child: Text('Marks')),
                        DropdownMenuItem(value: 'attendance', child: Text('Attendance')),
                      ],
                      onChanged: (v) => setState(() => _recordType = v ?? 'marks'),
                    ),
                    const SizedBox(height: 10),
                    TextField(controller: _roll, decoration: const InputDecoration(labelText: 'Student roll number', border: OutlineInputBorder())),
                    if (_recordType == 'marks') ...[
                      const SizedBox(height: 10),
                      TextField(controller: _testCode, decoration: const InputDecoration(labelText: 'Test code', border: OutlineInputBorder())),
                    ] else ...[
                      const SizedBox(height: 10),
                      if (_recordScope == 'regular') TextField(controller: _subjectId, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Subject ID (1 Maths, 2 Physics)', border: OutlineInputBorder())) else TextField(controller: _subjectName, decoration: const InputDecoration(labelText: 'Subject name (optional)', border: OutlineInputBorder())),
                      const SizedBox(height: 10),
                      TextField(controller: _attendanceDate, readOnly: true, decoration: const InputDecoration(labelText: 'Attendance date (YYYY-MM-DD)', border: OutlineInputBorder(), suffixIcon: Icon(Icons.calendar_today)), onTap: () async {
                        final now = DateTime.now();
                        FocusManager.instance.primaryFocus?.unfocus();
                        final picked = await showDatePicker(context: context, initialDate: now, firstDate: DateTime(now.year - 5), lastDate: DateTime(now.year + 1));
                        if (picked != null && mounted) setState(() => _attendanceDate.text = picked.toIso8601String().split('T').first);
                      }),
                    ],
                    if (_recordType == 'attendance') ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, value: _attendanceValue, decoration: const InputDecoration(labelText: 'Requested attendance status', border: OutlineInputBorder()), items: const [DropdownMenuItem(value: 'Present', child: Text('Present')), DropdownMenuItem(value: 'Absent', child: Text('Absent'))], onChanged: (v) => setState(() => _attendanceValue = v ?? 'Present')),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _saving ? null : _submitRequest,
                      icon: const Icon(Icons.send_outlined),
                      label: Text(_saving ? 'Sending...' : 'Send approval request'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(_isAdmin ? 'Requests awaiting review' : 'Approved requests', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 8),
          if (_error != null) ErrorNotice(_error!, title: 'Could not load requests', margin: const EdgeInsets.only(bottom: 12)),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: AppLoader())),
          if (!_loading && _requests.isEmpty) RevealCard(color: AppColors.surface, child: ListTile(title: Text(_isAdmin ? 'No edit requests found.' : 'No approved requests available.'), subtitle: const Text('Pull down or tap refresh to check again.'))),
          ..._requests.map((r) {
            final status = (r['status'] ?? 'Pending').toString();
            final type = (r['record_type'] ?? 'marks').toString();
            final student = (r['student_name'] ?? r['roll_no'] ?? '-').toString();
            final record = type == 'delete_test'
                ? 'Delete Test • ${r['test_code'] ?? '-'}'
                : type == 'schedule'
                    ? 'Test Schedule • ${r['test_code'] ?? '-'}'
                    : type == 'attendance'
                        ? 'Attendance • ${_formatAttendanceDate(r['attendance_date'])}'
                        : 'Marks • ${r['test_code'] ?? '-'}';
            return RevealCard(
              color: AppColors.surface,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(student, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text('${r['_source'] == 'test_batch' ? 'Test Batch' : 'Regular Student'} • Request #${r['id']}'),
                  const SizedBox(height: 4),
                  Text(record),
                  const SizedBox(height: 6),
                  Text('Faculty: ${r['requested_by_name'] ?? r['requested_by'] ?? '-'}'),
                  const SizedBox(height: 6),
                  Chip(label: Text(status)),
                  if (_isAdmin && status == 'Pending') Row(children: [
                    Expanded(child: FilledButton(onPressed: () => _review(r, 'approve'), child: const Text('Approve'))),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton(onPressed: () => _review(r, 'decline'), child: const Text('Reject'))),
                  ]),
                  if (!_isAdmin && status == 'Approved' && type != 'delete_test') SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => _apply(r), icon: const Icon(Icons.check_circle_outline), label: const Text('Apply approved edit'))),
                ]),
              ),
            );
          }),
          if (_actionMessage != null && _actionIsError)
            ErrorNotice(_actionMessage!)
          else if (_actionMessage != null) RevealCard(
            color: Colors.green.shade50,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_actionMessage!, style: TextStyle(color: Colors.green.shade800)),
            ),
          ),
        ],
      )),
    );
  }
}
