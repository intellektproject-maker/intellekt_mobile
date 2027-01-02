import 'package:intellekt_mobile/core/ui/depth.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/test_batch_provider.dart';
import '../../services/push_notification_service.dart';
import '../../routes/app_routes.dart';

class TestBatchDashboard extends StatefulWidget {
  const TestBatchDashboard({super.key});

  @override
  State<TestBatchDashboard> createState() => _TestBatchDashboardState();
}

class _TestBatchDashboardState extends State<TestBatchDashboard> {
  String _rollNo = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.read<AuthProvider>();
    final id = auth.user?.id.trim().toUpperCase() ?? '';
    if (id.isEmpty || !auth.isTestBatchStudent || _rollNo == id) return;
    _rollNo = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TestBatchProvider>().load(_rollNo);
    });
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AuthProvider>().logout();
    if (mounted) context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TestBatchProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Test Batch Dashboard'),
        actions: [
          _TestBatchNotificationBell(rollNo: _rollNo),
          IconButton(
            tooltip: 'Sign out',
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: ParallaxBackground(child: RefreshIndicator(
        onRefresh: () => provider.load(_rollNo),
        child: provider.isLoading && provider.student == null
            ? const SkeletonList(count: 5)
            : provider.error != null && provider.student == null
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 90),
                      AnimatedEmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load your Test Batch details',
                        message: provider.error,
                        action: FilledButton.icon(
                          onPressed: () => provider.load(_rollNo),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
                    children: staggered([
                      _ProfileCard(student: provider.student ?? {}),
                      const SizedBox(height: 16),
                      TiltCard(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () => context.push(AppRoutes.testBatchRegistration),
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: AppTones.header,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: AppTones.depth(2),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(17),
                                ),
                                child: const Icon(Icons.app_registration_rounded, color: Colors.white, size: 28),
                              ),
                              const SizedBox(width: 14),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Test Registration',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 3),
                                    Text(
                                      'View posted tests and register for your test date and slot.',
                                      style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.3),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const SectionTitle('Your progress'),
                      const SizedBox(height: 12),
                      SizedBox(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _AcademicSummaryLauncher(
                                title: 'Attendance',
                                value: '${provider.attendancePercentage.toStringAsFixed(1)}%',
                                ring: provider.attendancePercentage / 100,
                                icon: Icons.assignment_turned_in_rounded,
                                route: AppRoutes.testBatchAttendance,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _AcademicSummaryLauncher(
                                title: 'Marks',
                                value: '${provider.marks.length}',
                                caption: provider.marks.length == 1 ? 'test result' : 'test results',
                                icon: Icons.menu_book_rounded,
                                route: AppRoutes.testBatchMarks,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]),
                  ),
      )),
    );
  }
}

class _AcademicSummaryLauncher extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final String route;
  final double? ring;
  final String? caption;

  const _AcademicSummaryLauncher({
    required this.title,
    required this.value,
    required this.icon,
    required this.route,
    this.ring,
    this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final number = double.tryParse(value.replaceAll('%', ''));
    return TiltCard(
      onTap: () => context.push(route),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTones.haze, width: 1.2),
          boxShadow: AppTones.depth(),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [AppTones.royal, AppColors.primary]),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: Colors.white, size: 21),
                ),
                const Spacer(),
                const Icon(Icons.arrow_forward_rounded, size: 18, color: AppTones.periwinkle),
              ],
            ),
            const SizedBox(height: 14),
            if (ring != null)
              Center(
                child: ProgressRing(
                  value: ring!.isNaN ? 0 : ring!,
                  size: 92,
                  stroke: 9,
                ),
              )
            else
              Center(
                child: SizedBox(
                  height: 92,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CountUp(
                        number ?? 0,
                        style: const TextStyle(
                          fontSize: 38,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                        ),
                      ),
                      if (caption != null)
                        Text(caption!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final Map<String, dynamic> student;

  const _ProfileCard({required this.student});

  bool _hasSubject(Map<String, dynamic> student, String subject) {
    final selected = (student['subjects'] ?? '').toString().trim().toLowerCase();
    if (selected == 'both') return true;
    if (subject == 'physics') return selected == 'physics';
    if (subject == 'mathematics') return selected == 'mathematics';
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final subjects = <Widget>[
      if (_hasSubject(student, 'physics'))
        HeaderChip(
          icon: Icons.science_rounded,
          label: 'Physics: ${student['physics_test_series_name'] ?? student['test_series_name'] ?? '-'}',
        ),
      if (_hasSubject(student, 'mathematics'))
        HeaderChip(
          icon: Icons.functions_rounded,
          label: 'Maths: ${student['mathematics_test_series_name'] ?? student['test_series_name'] ?? '-'}',
        ),
    ];
    return HeroHeader(
      name: (student['name'] ?? 'Student').toString(),
      role: 'Test Batch',
      roleIcon: Icons.quiz_rounded,
      chips: [
        HeaderChip(icon: Icons.tag_rounded, label: (student['roll_no'] ?? '-').toString()),
        if ((student['class'] ?? '').toString().isNotEmpty)
          HeaderChip(
            icon: Icons.class_rounded,
            label: 'Class ${student['class']} ${student['board'] ?? ''}'.trim(),
          ),
        ...subjects,
      ],
    );
  }
}

class _Detail extends StatelessWidget {
  final String label;
  final dynamic value;

  const _Detail(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final text = value?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text(
        label + ': ' + (text.isEmpty ? '-' : text),
        style: const TextStyle(fontSize: 16, color: Color(0xFF374151)),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => RevealCard(
        margin: EdgeInsets.zero,
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(color: Color(0xFF6B7280))),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      );
}


class _TestBatchNotificationBell extends StatefulWidget {
  final String rollNo;
  const _TestBatchNotificationBell({required this.rollNo});

  @override
  State<_TestBatchNotificationBell> createState() =>
      _TestBatchNotificationBellState();
}

class _TestBatchNotificationBellState
    extends State<_TestBatchNotificationBell> {
  List<Map<String, dynamic>> _notifications = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  @override
  void didUpdateWidget(covariant _TestBatchNotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rollNo != widget.rollNo) _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    if (widget.rollNo.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final notifications = await PushNotificationService.instance
        .getInAppNotifications(widget.rollNo);
    if (!mounted) return;
    setState(() {
      _notifications = notifications;
      _loading = false;
    });
  }

  Future<void> _openNotifications() async {
    await _loadNotifications();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.notifications_none_rounded, color: AppColors.primary),
              SizedBox(width: 10),
              Text(
                'Notifications',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: _loading
                ? const Center(child: AppLoader())
                : _notifications.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No notifications yet.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _notifications.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final item = _notifications[index];
                          final title = item['title']?.toString() ?? 'INTELLEKT';
                          final body = item['body']?.toString() ?? '';
                          final parsedTimestamp = DateTime.tryParse(
                            item['timestamp']?.toString() ?? '',
                          );
                          // Notification timestamps are stored as ISO-8601.
                          // Render explicitly in IST, independent of device timezone.
                          final timestamp = parsedTimestamp?.toUtc().add(
                            const Duration(hours: 5, minutes: 30),
                          );
                          final hour = timestamp == null
                              ? 0
                              : timestamp.hour % 12 == 0
                                  ? 12
                                  : timestamp.hour % 12;
                          final timeText = timestamp == null
                              ? ''
                              : '${timestamp.day.toString().padLeft(2, '0')}/'
                                  '${timestamp.month.toString().padLeft(2, '0')}/'
                                  '${timestamp.year}, '
                                  '$hour:'
                                  '${timestamp.minute.toString().padLeft(2, '0')} '
                                  '${timestamp.hour >= 12 ? 'PM' : 'AM'} IST';

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 6,
                              horizontal: 0,
                            ),
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFE8EAF6),
                              foregroundColor: AppColors.primary,
                              child: Icon(Icons.notifications_none_rounded),
                            ),
                            title: Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                body + (timeText.isEmpty ? '' : '\n' + timeText),
                              ),
                            ),
                            onTap: () {
                              final rawData = item['data'];
                              final payload = rawData is Map
                                  ? Map<String, dynamic>.from(rawData)
                                  : <String, dynamic>{};
                              payload.putIfAbsent('title', () => title);
                              payload.putIfAbsent('body', () => body);
                              Navigator.of(dialogContext).pop();
                              PushNotificationService.instance
                                  .openNotificationData(payload);
                            },
                          );
                        },
                      ),
          ),
          actions: [
            if (_notifications.isNotEmpty)
              TextButton(
                onPressed: () async {
                  await PushNotificationService.instance
                      .clearInAppNotifications(widget.rollNo);
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  if (mounted) setState(() => _notifications = const []);
                },
                child: const Text('Clear all'),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasNotifications = _notifications.isNotEmpty;
    return Stack(
      alignment: Alignment.topRight,
      children: [
        IconButton(
          tooltip: 'Notifications',
          onPressed: _openNotifications,
          icon: const Icon(Icons.notifications_none_rounded),
        ),
        if (hasNotifications)
          IgnorePointer(
            child: Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(top: 9, right: 9),
              decoration: const BoxDecoration(
                color: Colors.redAccent,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }
}
