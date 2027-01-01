import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/depth.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/ui/motion.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/colors.dart';
import '../../core/constants/strings.dart';
import '../../core/api/api_client.dart';
import '../../models/faculty_model.dart';
import '../../models/faculty_task_model.dart';
import '../../repositories/faculty_repository.dart';
import '../../repositories/faculty_task_repository.dart';
import 'task_assignment_screen.dart';
import 'faculty_tasks_screen.dart';
import 'test_batch_student_status_screen.dart';
import 'test_batch_admin_actions_screen.dart';
import 'test_batch_students_screen.dart';
import 'test_batch_posted_tests_screen.dart';
import 'regular_edit_requests_screen.dart';
import 'faculty_enquiry_form_screen.dart';
import '../../routes/app_routes.dart';

class FacultyProfile extends StatefulWidget {
  final String facultyId;

  const FacultyProfile({super.key, required this.facultyId});

  @override
  State<FacultyProfile> createState() => _FacultyProfileState();
}

class _FacultyProfileState extends State<FacultyProfile> {
  final FacultyRepository _facultyRepository = FacultyRepository();
  final FacultyTaskRepository _taskRepository = FacultyTaskRepository();

  FacultyModel? _faculty;
  List<FacultyTaskModel> _myTasks = <FacultyTaskModel>[];
  List<FacultyTaskModel> _allTasks = <FacultyTaskModel>[];
  List<FacultyTaskModel> _dailyTasks = <FacultyTaskModel>[];
  List<FacultyModel> _facultyList = <FacultyModel>[];
  List<String> _classOptions = <String>[];
  List<String> _testCodes = <String>[];
  Set<String> _notifications = <String>{};
  bool _hasUnreadEditRequests = false;
  Timer? _editRequestPollTimer;
  bool _checkingEditRequests = false;

  String? _error;
  bool _loading = true;
  bool _tasksLoading = false;
  bool _allLoading = false;
  bool _dailyLoading = false;

  String _activeSection = '';
  String _selectedAdminBatch = 'Regular Batch';
  String _myFilter = 'All';
  String _allFilter = 'All';
  String _dailyFilter = 'All';

  String get _id => widget.facultyId.trim().toUpperCase();

  bool get _isAdmin => _id == 'IG001' || _id == 'IG002';

  bool get _canAccessTestBatch {
    if (_isAdmin) return true;
    if (!_id.startsWith('IG') || _id.length <= 4) return false;
    final sequence = int.tryParse(_id.substring(2));
    return sequence != null && sequence >= 3;
  }

  @override
  void initState() {
    super.initState();
    _loadEverything();
    if (_isAdmin) {
      _refreshEditRequestIndicator();
      _editRequestPollTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _refreshEditRequestIndicator(),
      );
    }
  }

  @override
  void dispose() {
    _editRequestPollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshEditRequestIndicator() async {
    if (!_isAdmin || _checkingEditRequests) return;
    _checkingEditRequests = true;
    try {
      final responses = await Future.wait([
        ApiClient().get(
          '/record-edit-requests',
          queryParameters: {'adminId': _id},
        ),
        ApiClient().get(
          '/test-batch/record-edit-requests',
          queryParameters: {'adminId': _id},
        ),
      ]);
      DateTime? latestPending;
      for (final response in responses) {
        final rows = response.data;
        if (rows is! List) continue;
        for (final item in rows) {
          if (item is! Map || item['status']?.toString() != 'Pending') continue;
          final createdAt = DateTime.tryParse((item['created_at'] ?? '').toString());
          if (createdAt != null &&
              (latestPending == null || createdAt.isAfter(latestPending))) {
            latestPending = createdAt;
          }
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final lastViewedRaw = prefs.getString('edit_requests_last_viewed_$_id');
      final lastViewed = lastViewedRaw == null
          ? null
          : DateTime.tryParse(lastViewedRaw);
      final hasUnread = latestPending != null &&
          (lastViewed == null || latestPending.isAfter(lastViewed));

      if (mounted && hasUnread != _hasUnreadEditRequests) {
        setState(() => _hasUnreadEditRequests = hasUnread);
      }
    } catch (e) {
      debugPrint('Edit request indicator refresh failed: $e');
    } finally {
      _checkingEditRequests = false;
    }
  }

  Future<void> _openEditRequests() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'edit_requests_last_viewed_$_id',
      DateTime.now().toUtc().toIso8601String(),
    );
    if (mounted) setState(() => _hasUnreadEditRequests = false);

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RegularEditRequestsScreen(userId: _id),
      ),
    );
    await _refreshEditRequestIndicator();
  }

  Future<void> _loadEverything() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final faculty = await _facultyRepository.getFacultyProfile(_id);

      List<FacultyTaskModel> myTasks = <FacultyTaskModel>[];
      try {
        myTasks = await _taskRepository.getMyTasks(_id);
      } catch (e) {
        debugPrint('Optional faculty task load failed: $e');
      }

      Set<String> notifications = <String>{};
      try {
        final notificationList = await _taskRepository.getFacultyNotifications(
          _id,
        );
        notifications = notificationList
            .where((item) => item['is_read'] != true)
            .map((item) => item['module_name']?.toString() ?? '')
            .where((item) => item.isNotEmpty)
            .toSet();
      } catch (e) {
        debugPrint('Optional faculty notification load failed: $e');
      }

      if (!mounted) return;

      if (!_isAdmin) {
        try {
          _facultyList = await _taskRepository.getFacultyList();
        } catch (e) {
          debugPrint('Faculty directory load failed: $e');
        }
      }

      if (!mounted) return;

      setState(() {
        _faculty = faculty;
        _myTasks = myTasks;
        _notifications = notifications;
        _loading = false;
      });

      if (_isAdmin) {
        await _loadAdminData();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = readableError(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadAdminData() async {
    try {
      List<FacultyTaskModel> allTasks = <FacultyTaskModel>[];
      List<FacultyTaskModel> dailyTasks = <FacultyTaskModel>[];
      List<FacultyModel> facultyList = <FacultyModel>[];
      List<String> classOptions = <String>[];
      List<String> testCodes = <String>[];

      try {
        allTasks = await _taskRepository.getAllTasks(_id);
      } catch (e) {
        debugPrint('All faculty tasks load failed: $e');
      }

      try {
        dailyTasks = await _taskRepository.getDailyTasks(_id);
      } catch (e) {
        debugPrint('Daily faculty tasks load failed: $e');
      }

      try {
        facultyList = await _taskRepository.getFacultyList();
      } catch (e) {
        debugPrint('Faculty list load failed: $e');
      }

      try {
        classOptions = await _taskRepository.getClassOptions();
      } catch (e) {
        debugPrint('Class options load failed: $e');
      }

      try {
        testCodes = await _taskRepository.getTestCodes();
      } catch (e) {
        debugPrint('Test codes load failed: $e');
      }

      if (!mounted) return;

      setState(() {
        _allTasks = allTasks;
        _dailyTasks = dailyTasks;
        _facultyList = facultyList;
        _classOptions = classOptions;
        _testCodes = testCodes;
      });
    } catch (e) {
      debugPrint('Optional admin task data failed: $e');
    }
  }

  Future<void> _refreshMyTasks() async {
    try {
      final tasks = await _taskRepository.getMyTasks(_id);
      if (mounted) setState(() => _myTasks = tasks);
    } catch (e) {
      _showMessage(readableError(e));
    }
  }

  Future<void> _refreshAdminTasks() async {
    if (!_isAdmin) return;

    try {
      final allTasks = await _taskRepository.getAllTasks(_id);
      if (mounted) setState(() => _allTasks = allTasks);
    } catch (e) {
      _showMessage(readableError(e));
    }

    try {
      final dailyTasks = await _taskRepository.getDailyTasks(_id);
      if (mounted) setState(() => _dailyTasks = dailyTasks);
    } catch (e) {
      _showMessage(readableError(e));
    }
  }

  Future<void> _markNotification(String module) async {
    if (!_notifications.contains(module)) return;

    if (mounted) {
      setState(() => _notifications.remove(module));
    }

    await _taskRepository.markNotificationRead(
      facultyId: _id,
      moduleName: module,
    );
  }

  List<FacultyTaskModel> _filtered(
    List<FacultyTaskModel> source,
    String filter,
  ) {
    switch (filter) {
      case 'Pending':
        return source.where((task) => !task.isCompleted).toList();
      case 'Completed':
        return source.where((task) => task.isCompleted).toList();
      case 'Overdue':
        return source.where((task) => task.isOverdue).toList();
      case 'Due Today':
        return source.where((task) => task.isDueToday).toList();
      default:
        return source;
    }
  }

  Future<void> _toggleTask(FacultyTaskModel task) async {
    try {
      await _taskRepository.updateTaskStatus(task.id, !task.isCompleted);
      await _refreshMyTasks();
      if (_isAdmin) await _refreshAdminTasks();
    } catch (e) {
      _showMessage(readableError(e));
    }
  }

  Future<void> _deleteTask(FacultyTaskModel task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Task'),
          content: const Text('Are you sure you want to delete this task?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await _taskRepository.deleteTask(task.id, _id);
      await _refreshMyTasks();
      await _refreshAdminTasks();
    } catch (e) {
      _showMessage(readableError(e));
    }
  }

  Future<void> _reassignTask(FacultyTaskModel task) async {
    if (_facultyList.isEmpty) {
      _showMessage('Faculty list is unavailable.');
      return;
    }

    final selected = await showDialog<FacultyModel>(
      context: context,
      builder: (dialogContext) {
        return SimpleDialog(
          title: const Text('Reassign Task'),
          children: _facultyList.map((faculty) {
            return SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, faculty),
              child: Text('${faculty.name} (${faculty.facultyId})'),
            );          }).toList(),
        );
      },
    );

    if (selected == null ||
        selected.facultyId.toUpperCase() == task.facultyId.toUpperCase()) {
      return;
    }

    try {
      await _taskRepository.reassignTask(
        taskId: task.id,
        facultyId: selected.facultyId,
        facultyName: selected.name,
      );
      await _refreshAdminTasks();
      await _refreshMyTasks();
    } catch (e) {
      _showMessage(readableError(e));
    }
  }

  Future<void> _showAssignmentForm() async {
    final assigned = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TaskAssignmentScreen(loginFacultyId: _id),
      ),
    );

    if (assigned == true && mounted) {
      _showMessage('Task assigned successfully');
      await _refreshAdminTasks();
      await _refreshMyTasks();
    }
  }

  Widget _drop<T>({
    required String label,
    required T? value,
    required List<T> items,
    String Function(T)? display,
    required ValueChanged<T?> onChanged,
  }) {
    final selectedValue = items.contains(value) ? value : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<T>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
        initialValue: selectedValue,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: items
            .map(
              (item) => DropdownMenuItem<T>(
                value: item,
                child: Text(
                  display?.call(item) ?? item.toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: _showRegularBatchTools ? _buildRegularBatchDrawer() : null,
      appBar: GradientAppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.primary,
        elevation: 0,
      ),
      body: ParallaxBackground(child: SafeArea(child: _buildBody())),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const SkeletonList(count: 6);
    }

    if (_error != null) {
      return Center(
        child: AnimatedEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Unable to load faculty profile',
          message: _error!,
          action: FilledButton.icon(
            onPressed: _loadEverything,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ),
      );
    }

    final faculty = _faculty;
    if (faculty == null) {
      return const Center(child: Text('Faculty profile not found.'));
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadEverything,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeSlideIn(index: 1, child: _ProfileHeader(faculty: faculty, isAdmin: _isAdmin)),
            const SizedBox(height: 20),
            FadeSlideIn(index: 1, child: _SectionCard(
              title: 'Personal Details',
              children: [
                _ProfileDetailRow(
                  icon: Icons.badge_outlined,
                  label: 'Faculty ID',
                  value: faculty.facultyId,
                ),
                _ProfileDetailRow(
                  icon: Icons.person_outline_rounded,
                  label: 'Name',
                  value: faculty.name,
                ),
                _ProfileDetailRow(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: faculty.email,
                ),
                _ProfileDetailRow(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: faculty.phone,
                  showDivider: false,
                ),
              ],
            )),
            const SizedBox(height: 24),
            if (_canAccessTestBatch) ...[
              _buildAdminBatchToggle(),
              const SizedBox(height: 20),
            ],
            if (!_canAccessTestBatch || _selectedAdminBatch == 'Regular Batch') ...[
              FadeSlideIn(index: 3, child: SectionTitle('Regular Batch Features')),
              const SizedBox(height: 12),
              _buildRegularBatchTools(),
            ],
            if (_canAccessTestBatch && _selectedAdminBatch == 'Test Batch') ...[
              FadeSlideIn(index: 3, child: SectionTitle('Test Batch Features')),
              const SizedBox(height: 12),
              _buildTestBatchTools(),
            ],
          ],
        ),
      ),
    );
  }

  bool get _showRegularBatchTools =>
      !_canAccessTestBatch || _selectedAdminBatch == 'Regular Batch';

  Widget _buildRegularBatchDrawer() {
    return Drawer(
      child: SafeArea(
        child: ListTileTheme(
          data: ListTileThemeData(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            titleTextStyle: const TextStyle(
              color: AppColors.primary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppTones.navy, AppTones.royal],
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: AppTones.depth(),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 28),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Teaching Tools',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Regular Batch',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.assignment_outlined, color: AppColors.primary),
              title: const Text('Enquiry Form'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FacultyEnquiryFormScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.checklist_outlined, color: AppColors.primary),
              title: const Text('Task Management'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => FacultyTasksScreen(
                      facultyId: _id,
                      facultyOnly: !_isAdmin,
                    ),
                  ),
                );
              },
            ),
            if (_isAdmin)
              ListTile(
                leading: const Icon(Icons.mark_email_unread_outlined, color: AppColors.primary),
                title: const Text('Enquiries & Requests'),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push(AppRoutes.facultyEnquiriesRequests);
                },
              ),
          ].map((w) => w is ListTile
              ? Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), child: w)
              : w).toList(),
        ),
        ),
      ),
    );
  }

  Widget _buildAdminBatchToggle() {
    final right = _selectedAdminBatch == 'Test Batch';
    return FadeSlideIn(
      index: 2,
      child: Container(
        height: 56,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          gradient: AppTones.header,
          borderRadius: BorderRadius.circular(40),
          boxShadow: AppTones.depth(1.5),
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: AppMotion.medium,
              curve: AppMotion.bounce,
              alignment: right ? Alignment.centerRight : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(36),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                _batchToggleOption('Regular Batch', Icons.groups_rounded),
                _batchToggleOption('Test Batch', Icons.quiz_rounded),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _batchToggleOption(String label, IconData icon) {
    final selected = _selectedAdminBatch == label;
    final color = selected ? AppColors.primary : Colors.white;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _selectedAdminBatch = label;
            _activeSection = '';
          });
        },
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: AppMotion.medium,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  scale: selected ? 1 : 0.85,
                  duration: AppMotion.medium,
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 6),
                Text(label),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegularBatchTools() {
    final tools = <Widget>[
      _TeachingToolCard(
        icon: Icons.assignment_outlined,
        title: 'Test',
        subtitle: 'Enter marks using manually entered test codes',
        onTap: _showRegularTestOptions,
      ),
      _TeachingToolCard(
        icon: Icons.calendar_month_outlined,
        title: 'Attendance',
        subtitle: 'Enter and manage regular batch attendance',
        onTap: () => context.push(AppRoutes.facultyEnterAttendance),
      ),
      _TeachingToolCard(
        icon: Icons.manage_accounts_outlined,
        title: 'Manage',
        subtitle: 'Manage regular students and faculty accounts',
        onTap: _showManageOptions,
      ),
    ];

    if (_isAdmin) {
      tools.addAll([
        _TeachingToolCard(
          icon: Icons.rule_outlined,
          title: 'Edit Requests',
          subtitle: 'Review faculty requests to edit attendance and marks',
          showNotificationDot: _hasUnreadEditRequests,
          onTap: _openEditRequests,
        ),
        _TeachingToolCard(
          icon: Icons.event_repeat_outlined,
          title: 'Date Change Requests',
          subtitle: 'Record parent requests to change test dates',
          onTap: () => context.push(AppRoutes.facultyDateChangeRequests),
        ),
        _TeachingToolCard(
          icon: Icons.analytics_outlined,
          title: 'Student Records',
          subtitle: 'View regular student academic records',
          onTap: () => context.push(AppRoutes.facultyStudentRecords),
        ),
        _TeachingToolCard(
          icon: Icons.fact_check_outlined,
          title: 'Admission Status',
          subtitle: 'PDF and WhatsApp',
          onTap: () => context.push(AppRoutes.facultyAdmissionStatus),
        ),
        _TeachingToolCard(
          icon: Icons.dashboard_outlined,
          title: 'Admissions Dashboard',
          subtitle: 'Opens in browser',
          onTap: _openAdmissionsDashboard,
        ),
      ]);
    }

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 0.95,
      children: staggered(tools, start: 4),
    );
  }

  /// Opens the separate Admissions web app in the browser. It has its own
  /// login, so no GenieCampus session or ID is passed to it.
  Future<void> _openAdmissionsDashboard() async {
    if (!_isAdmin) return;
    try {
      final opened = await launchUrl(
        Uri.parse(AppStrings.admissionsDashboardUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) _showMessage('Could not open the Admissions dashboard.');
    } catch (e) {
      debugPrint('Admissions dashboard open failed: $e');
      _showMessage('Could not open the Admissions dashboard.');
    }
  }

  Future<void> _showManageOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Manage',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(
                Icons.manage_accounts_outlined,
                color: AppColors.primary,
              ),
              title: const Text('Students'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push(AppRoutes.manageStudents);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.badge_outlined,
                color: AppColors.primary,
              ),
              title: const Text('Faculty'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push(AppRoutes.manageFaculty);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showRegularTestOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Test',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note_outlined, color: AppColors.primary),
              title: const Text('Enter Marks'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push(AppRoutes.facultyEnterMarks);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestBatchTools() {
    Widget actionCard({
      required IconData icon,
      required String title,
      required String subtitle,
    }) {
      return _TeachingToolCard(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TestBatchAdminActionsScreen(
              adminId: _id,
              initialTabIndex: 0,
            ),
          ),
        ),
      );
    }

    Widget standaloneCard({
      required IconData icon,
      required String title,
      required String subtitle,
      required Widget screen,
    }) {
      return _TeachingToolCard(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => screen),
        ),
      );
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _TeachingToolCard(
                icon: Icons.groups_2_outlined,
                title: 'Registration Status',
                subtitle: 'Registered, completed and lapsed students',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TestBatchStudentStatusScreen(adminId: _id),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: actionCard(
                icon: Icons.dashboard_customize_outlined,
                title: 'Test & Class Management',
                subtitle: 'Post tests, enter marks and manage attendance',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: standaloneCard(
                icon: Icons.people_alt_outlined,
                title: 'Students',
                subtitle: 'View and manage Test Batch students',
                screen: TestBatchStudentsScreen(adminId: _id),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: standaloneCard(
                icon: Icons.edit_calendar_outlined,
                title: 'Already Posted Tests',
                subtitle: 'View posted tests and edit their schedules',
                screen: TestBatchPostedTestsScreen(facultyId: _id),
              ),
            ),
          ],
        ),
      ].asMap().entries.map((e) => FadeSlideIn(index: 4 + e.key, child: e.value)).toList(),
    );
  }

  Widget _buildTaskBoxes() {
    if (_isAdmin) {
      return _TaskBox(
        title: 'Tasks',
        description: 'View assigned tasks, daily tasks, assign tasks and manage your checklist.',
        notification: _notifications.isNotEmpty,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => FacultyTasksScreen(facultyId: _id)),
        ),
      );
    }
    final boxes = <Widget>[
      _TaskBox(title: 'Notifications', description: 'View faculty notifications and updates.',
        notification: _notifications.isNotEmpty, onTap: () => context.push(AppRoutes.facultyNotifications)),
      _TaskBox(title: 'My Task Checklist', description: 'View, filter and update my assigned tasks.',
        notification: _notifications.contains('tasks'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FacultyTasksScreen(facultyId: _id, facultyOnly: true)))),
    ];
    return Column(
      children: staggered([
        for (final b in boxes) Padding(padding: const EdgeInsets.only(bottom: 12), child: b),
      ], start: 6),
    );
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

class _TaskPanel extends StatelessWidget {
  final String title;
  final List<FacultyModel> facultyList;
  final bool loading;
  final List<FacultyTaskModel> tasks;
  final String filter;
  final ValueChanged<String> onFilter;
  final List<FacultyTaskModel> stats;
  final bool showCheckbox;
  final bool canManage;
  final Future<void> Function(FacultyTaskModel) onToggle;
  final Future<void> Function(FacultyTaskModel) onDelete;
  final Future<void> Function(FacultyTaskModel) onReassign;

  const _TaskPanel({
    required this.title,
    required this.facultyList,    required this.loading,
    required this.tasks,
    required this.filter,
    required this.onFilter,
    required this.stats,
    required this.showCheckbox,
    required this.canManage,
    required this.onToggle,
    required this.onDelete,
    required this.onReassign,
  });

  int _count(String type) {
    if (type == 'pending') {
      return stats.where((task) => !task.isCompleted).length;
    }
    if (type == 'completed') {
      return stats.where((task) => task.isCompleted).length;
    }
    if (type == 'overdue') {
      return stats.where((task) => task.isOverdue).length;
    }
    return stats.where((task) => task.isDueToday).length;
  }

  String _assignedByDisplay(FacultyTaskModel task) {
    final assignedById = task.assignedBy.trim().toUpperCase();

    for (final faculty in facultyList) {
      if (faculty.facultyId.trim().toUpperCase() == assignedById &&
          faculty.name.trim().isNotEmpty) {
        return '${faculty.name} (${faculty.facultyId})';
      }
    }

    return task.assignedBy;
  }

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: title,
      children: [
        GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.5,
          children: [
            _StatBox(
              label: 'Pending',
              value: _count('pending'),
              type: 'pending',
            ),
            _StatBox(
              label: 'Completed',
              value: _count('completed'),
              type: 'completed',
            ),
            _StatBox(
              label: 'Overdue',
              value: _count('overdue'),
              type: 'overdue',
            ),
            _StatBox(label: 'Due Today', value: _count('today'), type: 'today'),
          ],
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
          initialValue: filter,
          decoration: const InputDecoration(
            labelText: 'Filter Tasks',
            border: OutlineInputBorder(),
          ),
          items: const ['All', 'Pending', 'Completed', 'Overdue', 'Due Today']
              .map(
                (value) =>
                    DropdownMenuItem<String>(value: value, child: Text(value)),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) onFilter(value);
          },
        ),
        const SizedBox(height: 16),
        if (loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: AppLoader(color: AppColors.primary),
            ),
          )
        else if (tasks.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No tasks assigned for this filter.'),
          )
        else
          ...tasks.map(
            (task) => _TaskCard(
              task: task,
              showCheckbox: showCheckbox,
              canManage: canManage,
              onToggle: () => onToggle(task),
              onDelete: () => onDelete(task),
              onReassign: () => onReassign(task),
              assignedByDisplay: _assignedByDisplay(task),
            ),
          ),
      ],
    );
  }
}

class _TaskCard extends StatelessWidget {
  final FacultyTaskModel task;
  final String assignedByDisplay;
  final bool showCheckbox;
  final bool canManage;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback onReassign;

  const _TaskCard({
    required this.task,
    required this.assignedByDisplay,
    required this.showCheckbox,
    required this.canManage,
    required this.onToggle,
    required this.onDelete,
    required this.onReassign,
  });

  @override
  Widget build(BuildContext context) {
    Color border = AppColors.border;
    Color background = AppColors.surface;

    if (task.taskType == 'Daily' || task.isOverdue) {
      border = Colors.red.shade200;
      background = Colors.red.shade50;
    } else if (task.isDueToday) {
      border = Colors.amber.shade200;
      background = Colors.amber.shade50;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showCheckbox)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Checkbox(
                value: task.isCompleted,
                onChanged: (_) => onToggle(),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${task.facultyName} (${task.facultyId})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 7),
                _TaskLine('Class', task.className),
                _TaskLine('Task Frequency', task.taskType),
                _TaskLine('Priority', task.priority),
                _TaskLine(
                  'Test Code',
                  task.subjectName.isEmpty ? '-' : task.subjectName,
                ),
                _TaskLine(
                  'Total Test Note',
                  task.totalTestNote.isEmpty ? '-' : task.totalTestNote,
                ),
                _TaskLine('Due Date', task.dueDateLabel ?? '-'),
                _TaskLine(
                  'Other Tasks',
                  task.otherTasks.isEmpty ? '-' : task.otherTasks,
                ),
                if (task.isCompleted) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Completed${task.completedAt == null ? '' : ' on ${task.completedAt}'}',
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (task.assignedBy.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Assigned by: $assignedByDisplay',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
                if (canManage) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: onReassign,
                        child: const Text('Reassign'),
                      ),
                      OutlinedButton(
                        onPressed: onDelete,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskLine extends StatelessWidget {
  final String label;
  final String value;

  const _TaskLine(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}

class _TaskBox extends StatelessWidget {
  final String title;
  final String description;
  final bool notification;
  final bool active;
  final VoidCallback onTap;

  const _TaskBox({
    required this.title,
    required this.description,
    required this.onTap,
    this.notification = false,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final icon = title.toLowerCase().contains('notification')
        ? Icons.notifications_active_rounded
        : Icons.task_alt_rounded;
    return TiltCard(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: active ? AppColors.primary : AppTones.haze,
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            FloatAbove(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  FeatureTile.iconBuilder?.call(icon, AppTones.royal) ??
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: const LinearGradient(
                            colors: [AppTones.royal, AppTones.navy],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppTones.royal.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Icon(icon, color: Colors.white),
                      ),
                  if (notification)
                    const Positioned(top: -3, right: -3, child: _PulsingDot()),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 14.5,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final int value;
  final String type;

  const _StatBox({
    required this.label,
    required this.value,
    required this.type,
  });

  @override
  Widget build(BuildContext context) {
    final Color border;
    final Color background;
    final Color text;

    switch (type) {
      case 'completed':
        border = Colors.green.shade200;
        background = Colors.green.shade50;
        text = Colors.green.shade800;
        break;
      case 'overdue':
        border = Colors.red.shade200;
        background = Colors.red.shade50;
        text = Colors.red.shade800;
        break;
      case 'today':
        border = Colors.amber.shade200;
        background = Colors.amber.shade50;
        text = Colors.amber.shade900;
        break;
      default:
        border = AppTones.mist;
        background = AppTones.haze;
        text = AppColors.primary;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              color: text,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '$value',
            style: TextStyle(
              color: text,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  final VoidCallback onAssign;

  const _AssignmentCard({required this.onAssign});

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Task Assignment',
      children: [
        const Text(
          'Create and assign weekly or daily tasks to faculty members.',
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onAssign,
            icon: const Icon(Icons.add_task_outlined),
            label: const Text('Assign Task'),
          ),
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final FacultyModel faculty;
  final bool isAdmin;

  const _ProfileHeader({required this.faculty, this.isAdmin = false});

  @override
  Widget build(BuildContext context) {
    return HeroHeader(
      name: faculty.name,
      role: isAdmin ? 'Admin' : 'Faculty',
      roleIcon: isAdmin
          ? Icons.admin_panel_settings_rounded
          : Icons.co_present_rounded,
      chips: [
        HeaderChip(icon: Icons.badge_rounded, label: faculty.facultyId),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return _ExpandableSection(title: title, children: children);
  }
}

/// Card with a header that collapses and expands its content smoothly.
class _ExpandableSection extends StatefulWidget {
  final String title;
  final List<Widget> children;
  const _ExpandableSection({required this.title, required this.children});

  @override
  State<_ExpandableSection> createState() => _ExpandableSectionState();
}

class _ExpandableSectionState extends State<_ExpandableSection> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTones.haze, width: 1.2),
        boxShadow: AppTones.depth(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0 : -0.25,
                    duration: AppMotion.medium,
                    curve: AppMotion.emphasized,
                    child: const Icon(
                      Icons.expand_more_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.medium,
            curve: AppMotion.emphasized,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                    child: Column(children: staggered(widget.children, start: 2)),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _ProfileDetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool showDivider;

  const _ProfileDetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTones.haze, AppTones.mist],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 20, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      value.isEmpty ? '-' : value,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider) const Divider(height: 1, color: AppTones.haze),
      ],
    );
  }
}

class _TeachingToolCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool showNotificationDot;

  const _TeachingToolCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.showNotificationDot = false,
  });

  static const _tints = [
    AppTones.royal,
    AppTones.indigo,
    Color(0xFF4F5BD5),
    AppTones.royal,
  ];

  @override
  Widget build(BuildContext context) {
    final tint = _tints[title.length % _tints.length];
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        FeatureTile(
          icon: icon,
          title: title,
          subtitle: subtitle,
          tint: tint,
          onTap: onTap,
        ),
        if (showNotificationDot)
          const Positioned(top: 10, left: 54, child: _PulsingDot()),
      ],
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot();

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 12 + 12 * _c.value,
            height: 12 + 12 * _c.value,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.red.withValues(alpha: 0.35 * (1 - _c.value)),
            ),
          ),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.red,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ],
      ),
    );
  }
}
