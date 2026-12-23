import 'package:intellekt_mobile/core/ui/depth.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/colors.dart';
import '../../../core/widgets/intellekt_wordmark.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/student/marks_provider.dart';
import '../../../providers/student/attendance_provider.dart';
import '../../../providers/student/student_provider.dart';
import '../../../routes/app_routes.dart';

class StudentDashboard extends StatefulWidget {
  const StudentDashboard({super.key});

  @override
  State<StudentDashboard> createState() => _StudentDashboardState();
}

class _StudentDashboardState extends State<StudentDashboard> {
  String _rollNo = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final authenticatedId =
    context.read<AuthProvider>().user?.id.trim().toUpperCase();

    if (authenticatedId == null || authenticatedId.isEmpty) {
      return;
    }

    if (_rollNo != authenticatedId) {
      _rollNo = authenticatedId;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        context.read<StudentProvider>().loadStudent(_rollNo);
        context.read<MarksProvider>().loadMarks(_rollNo);
        context.read<AttendanceProvider>().loadAttendance(_rollNo);
      });
    }
  }

  void _openMarks() {
    context.push('${AppRoutes.studentMarks}?roll=$_rollNo');
  }

  void _openAttendance() {
    context.push('${AppRoutes.studentAttendance}?roll=$_rollNo');
  }

  void _openFee() {
    context.push('${AppRoutes.studentFee}?roll=$_rollNo');
  }

  void _openRequestPdf() {
    context.push('${AppRoutes.studentRequestPdf}?roll=$_rollNo');
  }

  @override
  Widget build(BuildContext context) {
    final studentProvider = context.watch<StudentProvider>();
    final marksProvider = context.watch<MarksProvider>();
    final attendanceProvider = context.watch<AttendanceProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: _StudentDrawer(rollNo: _rollNo),
      body: ParallaxBackground(
        child: SafeArea(
          child: _buildBody(
            studentProvider,
            marksProvider,
            attendanceProvider,
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
      StudentProvider studentProvider,
      MarksProvider marksProvider,
      AttendanceProvider attendanceProvider,
      ) {
    if (studentProvider.isLoading) {
      return const SkeletonList(count: 6);
    }

    if (studentProvider.error != null) {
      return Center(
        child: AnimatedEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your dashboard',
          message: studentProvider.error!,
        ),
      );
    }

    final student = studentProvider.student;

    if (student == null) {
      return const Center(child: Text('Student data not found'));
    }

    final rawSubjectIds = student['subject_ids'];
    final List<dynamic> enrolledSubjectIds;

    if (rawSubjectIds is List) {
      enrolledSubjectIds = rawSubjectIds;
    } else if (rawSubjectIds is num) {
      enrolledSubjectIds = [rawSubjectIds];
    } else if (rawSubjectIds is String && rawSubjectIds.trim().isNotEmpty) {
      enrolledSubjectIds = rawSubjectIds
          .replaceAll('[', '')
          .replaceAll(']', '')
          .split(',')
          .map((value) => int.tryParse(value.trim()))
          .whereType<int>()
          .toList();
    } else {
      enrolledSubjectIds = [];
    }

    // If the profile response omits subject_ids, use subject IDs present in
    // the student's marks as a safe fallback for the Regular Student card.
    final visibleSubjectIds = enrolledSubjectIds.isNotEmpty
        ? enrolledSubjectIds
        : marksProvider.marks
            .map((mark) => int.tryParse(mark['subject_id']?.toString() ?? ''))
            .whereType<int>()
            .where((id) => id == 1 || id == 2)
            .toSet()
            .toList();

    final name = (student['name'] ?? 'Student').toString();
    final attendanceReady =
        !attendanceProvider.isLoading && attendanceProvider.error == null;
    final showMarks = visibleSubjectIds
        .any((id) => id.toString() == '1' || id.toString() == '2');

    final cards = <Widget>[
      Row(
        children: [
          Builder(
            builder: (context) => Pressable(
              onTap: () => Scaffold.of(context).openDrawer(),
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: AppTones.depth(),
                ),
                child: const Icon(Icons.menu_rounded, color: AppColors.primary),
              ),
            ),
          ),
          const Spacer(),
          const Text(
            'Intellekt',
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
      const Scene3DSlot(
        kind: SceneKind.books,
        height: 200,
        fallbackIcon: Icons.auto_stories_rounded,
      ),
      HeroHeader(
        name: name,
        role: 'Student',
        roleIcon: Icons.school_rounded,
        chips: [
          HeaderChip(
            icon: Icons.tag_rounded,
            label: student['roll_no']?.toString() ?? '-',
          ),
          if ((student['class'] ?? '').toString().isNotEmpty)
            HeaderChip(
              icon: Icons.class_rounded,
              label: 'Class ${student['class']} ${student['board'] ?? ''}'.trim(),
            ),
        ],
      ),
      _AttendanceHighlight(
        ready: attendanceReady,
        loading: attendanceProvider.isLoading,
        percentage: attendanceProvider.attendancePercentage,
        present: attendanceProvider.attendance
            .where((r) => r['status']?.toString().trim().toLowerCase() == 'present')
            .length,
        absent: attendanceProvider.attendance
            .where((r) => r['status']?.toString().trim().toLowerCase() == 'absent')
            .length,
        onTap: _openAttendance,
      ),
      if (showMarks && !marksProvider.isLoading && marksProvider.error == null) ...[
        const SectionTitle('Your subjects'),
        Builder(builder: (context) {
          final subjects = visibleSubjectIds
              .map((id) => int.tryParse(id.toString()))
              .whereType<int>()
              .where((id) => id == 1 || id == 2)
              .toSet()
              .toList()
            ..sort();
          return Carousel3D(
            height: 172,
            itemCount: subjects.length,
            itemBuilder: (context, i) {
              final id = subjects[i];
              return _SubjectSpotlight(
                title: id == 1 ? 'Mathematics' : 'Physics',
                icon: id == 1 ? Icons.functions_rounded : Icons.science_rounded,
                value: marksProvider.dashboardValueForSubjects([id]),
                subtitle: marksProvider.dashboardSubtitleForSubjects([id]),
                onTap: _openMarks,
              );
            },
          );
        }),
      ],
      const SectionTitle('Quick access'),
      if (showMarks)
        _DashboardCard(
          icon: Icons.menu_book_rounded,
          title: 'Marks',
          value: marksProvider.isLoading
              ? 'Loading...'
              : marksProvider.error != null
                  ? 'Unavailable'
                  : marksProvider.dashboardValueForSubjects(visibleSubjectIds),
          subtitle: marksProvider.dashboardSubtitleForSubjects(visibleSubjectIds),
          tint: AppTones.royal,
          onTap: _openMarks,
        ),
      _DashboardCard(
        icon: Icons.account_balance_wallet_rounded,
        title: 'Fee',
        value: 'View',
        subtitle: 'Fee Details',
        tint: const Color(0xFF2B5FB8),
        onTap: _openFee,
      ),
      _DashboardCard(
        icon: Icons.description_rounded,
        title: 'Date Change Requests',
        value: 'Open',
        subtitle: 'View your recorded date-change requests',
        tint: AppTones.indigo,
        onTap: _openRequestPdf,
      ),
      _StudentProfileCard(student: student),
    ];

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        await Future.wait<void>([
          context.read<MarksProvider>().loadMarks(_rollNo),
          context.read<AttendanceProvider>().loadAttendance(_rollNo),
        ]);
      },
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
        itemCount: cards.length,
        separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 16 : 18),
        itemBuilder: (_, i) => FadeSlideIn(index: i, child: cards[i]),
      ),
    );
  }
}

class _AttendanceHighlight extends StatelessWidget {
  final bool ready;
  final bool loading;
  final double percentage;
  final int present;
  final int absent;
  final VoidCallback onTap;

  const _AttendanceHighlight({
    required this.ready,
    required this.loading,
    required this.percentage,
    required this.present,
    required this.absent,
    required this.onTap,
  });

  Widget _openPill() => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: AppTones.haze,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'View details',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
              SizedBox(width: 4),
              Icon(Icons.arrow_forward_rounded, size: 15, color: AppColors.primary),
            ],
          ),
        ),
      );

  Widget _back() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: AppTones.header,
          borderRadius: BorderRadius.circular(26),
          boxShadow: AppTones.depth(1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Attendance breakdown',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Row(
              children: [
                for (final (label, value, color) in [
                  ('Present', present, const Color(0xFF7EE2A0)),
                  ('Absent', absent, const Color(0xFFFF9C9C)),
                  ('Total', present + absent, Colors.white),
                ])
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CountUp(value, style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w900)),
                        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
              ],
            ),
            const Spacer(),
            const Text('Tap to flip back', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pct = percentage.isNaN ? 0.0 : percentage;
    final mood = pct >= 85
        ? ('Excellent attendance! Keep it up', Icons.emoji_events_rounded)
        : pct >= 75
            ? ('Good going, stay consistent', Icons.thumb_up_alt_rounded)
            : ('Let\'s improve your attendance', Icons.trending_up_rounded);
    return FlipCard(
      back: _back(),
      front: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppTones.haze, width: 1.2),
          boxShadow: AppTones.depth(1.2),
        ),
        child: Row(
          children: [
            loading
                ? const SizedBox(width: 104, height: 104, child: Center(child: AppLoader()))
                : ProgressRing(
                    value: ready ? pct / 100 : 0,
                    size: 104,
                    label: 'present',
                  ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Attendance',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (ready)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(mood.$2, size: 18, color: AppTones.royal),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            mood.$1,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      loading ? 'Loading...' : 'Unavailable',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  const SizedBox(height: 12),
                  _openPill(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentProfileCard extends StatefulWidget {
  final Map<String, dynamic> student;

  const _StudentProfileCard({required this.student});

  @override
  State<_StudentProfileCard> createState() => _StudentProfileCardState();
}

class _StudentProfileCardState extends State<_StudentProfileCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final student = widget.student;
    final rows = [
      (Icons.tag_rounded, 'Roll No', student['roll_no']),
      (Icons.person_rounded, 'Name', student['name']),
      (Icons.class_rounded, 'Class', student['class']),
      (Icons.account_balance_rounded, 'Board', student['board']),
      (Icons.phone_rounded, 'Phone', student['phone']),
      (Icons.email_rounded, 'Email', student['email']),
      (Icons.apartment_rounded, 'School Name', student['school_name']),
    ];
    return Container(
      width: double.infinity,
      decoration: _cardDecoration(),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
              child: Row(
                children: [
                  const Icon(Icons.badge_rounded, color: AppColors.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'My Profile',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: AppMotion.medium,
                    curve: AppMotion.emphasized,
                    child: const Icon(Icons.expand_more_rounded, color: AppColors.primary),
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
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Column(
                      children: staggered([
                        for (final r in rows)
                          _StudentDetail(
                            icon: r.$1,
                            label: r.$2,
                            value: (r.$3 ?? '-').toString(),
                          ),
                      ]),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _StudentDetail extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StudentDetail({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTones.haze,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                ),
                const SizedBox(height: 2),
                Text(
                  value.isEmpty ? '-' : value,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final Color tint;
  final VoidCallback? onTap;

  const _DashboardCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    this.tint = AppTones.royal,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TiltCard(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: _cardDecoration(),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  colors: [tint, Color.lerp(tint, AppColors.primary, 0.6)!],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: tint.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 27),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: AnimatedSwitcher(
                    duration: AppMotion.medium,
                    child: Text(
                      value,
                      key: ValueKey(value),
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Icon(Icons.arrow_forward_rounded, size: 18, color: AppTones.periwinkle),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentDrawer extends StatelessWidget {
  final String rollNo;

  const _StudentDrawer({required this.rollNo});

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You will need your Student ID and password to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    await context.read<AuthProvider>().logout();
    if (context.mounted) context.go(AppRoutes.login);
  }

  void _go(BuildContext context, String route) {
    Navigator.pop(context);
    context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 30, 18, 26),
              decoration: const BoxDecoration(
                color: Color(0xFFF0F2FD),
                borderRadius: BorderRadius.only(
                  bottomRight: Radius.circular(30),
                ),
              ),
              child: Row(
                children: [
                  const Expanded(child: IntellektWordmark(fontSize: 31)),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _DrawerItem(
              icon: Icons.dashboard_rounded,
              label: 'Dashboard',
              selected: true,
              onTap: () => Navigator.pop(context),
            ),
            _DrawerItem(
              icon: Icons.assignment_turned_in_outlined,
              label: 'Attendance',
              onTap: () => _go(
                context,
                '${AppRoutes.studentAttendance}?roll=$rollNo',
              ),
            ),
            _DrawerItem(
              icon: Icons.menu_book_rounded,
              label: 'Marks',
              onTap: () =>
                  _go(context, '${AppRoutes.studentMarks}?roll=$rollNo'),
            ),
            _DrawerItem(
              icon: Icons.account_balance_wallet_outlined,
              label: 'Fee',
              onTap: () =>
                  _go(context, '${AppRoutes.studentFee}?roll=$rollNo'),
            ),
            _DrawerItem(
              icon: Icons.description_outlined,
              label: 'Date Change Requests',
              onTap: () => _go(
                context,
                '${AppRoutes.studentRequestPdf}?roll=$rollNo',
              ),
            ),
            const Spacer(),
            const Divider(height: 1, indent: 20, endIndent: 20),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
              child: _DrawerItem(
                icon: Icons.logout_rounded,
                label: 'Sign Out',
                foregroundColor: const Color(0xFFB3261E),
                onTap: () => _signOut(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Color foregroundColor;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.foregroundColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: ListTile(
        onTap: onTap,
        selected: selected,
        selectedTileColor: const Color(0xFFE8ECFD),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(icon, color: foregroundColor),
        title: Text(
          label,
          style: TextStyle(
            color: foregroundColor,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        trailing: selected
            ? const Icon(Icons.chevron_right_rounded, color: AppColors.primary)
            : null,
      ),
    );
  }
}

BoxDecoration _cardDecoration() {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: AppTones.haze, width: 1.2),
    boxShadow: AppTones.depth(),
  );
}

class _SubjectSpotlight extends StatelessWidget {
  final String title;
  final IconData icon;
  final String value;
  final String subtitle;
  final VoidCallback onTap;

  const _SubjectSpotlight({
    required this.title,
    required this.icon,
    required this.value,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TiltCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(26),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Container(
          decoration: const BoxDecoration(gradient: AppTones.header),
          child: Stack(
            children: [
              Positioned(
                right: -18,
                bottom: -24,
                child: Icon(icon, size: 150, color: Colors.white.withValues(alpha: 0.10)),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        FloatAbove(
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Icon(icon, color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
