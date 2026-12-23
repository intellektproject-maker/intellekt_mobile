import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/colors.dart';
import '../../models/faculty_model.dart';
import '../../models/faculty_task_model.dart';
import '../../repositories/faculty_task_repository.dart';
import 'task_assignment_screen.dart';

class FacultyTasksScreen extends StatefulWidget {
  final String facultyId;
  final bool facultyOnly;
  final String initialFilter;
  final String? initialTaskId;
  const FacultyTasksScreen({super.key, required this.facultyId, this.facultyOnly = false, this.initialFilter = 'All', this.initialTaskId});

  @override
  State<FacultyTasksScreen> createState() => _FacultyTasksScreenState();
}

class _FacultyTasksScreenState extends State<FacultyTasksScreen> with SingleTickerProviderStateMixin {
  final _repo = FacultyTaskRepository();
  late final TabController _tabs;
  final _pages = PageController();
  List<FacultyTaskModel> _all = [], _daily = [], _mine = [];
  List<FacultyModel> _faculty = [];
  bool _loadingAll = false, _loadingDaily = false, _loadingMine = false;
  String _allFilter = 'All', _dailyFilter = 'All', _mineFilter = 'All';
  String get _id => widget.facultyId.trim().toUpperCase();
  bool get _admin => _id == 'IG001' || _id == 'IG002';
  static const _titles = ['All Faculty Assigned Tasks', 'All Faculty Daily Tasks', 'Task Assignment', 'My Task Checklist'];

  @override
  void initState() {
    super.initState();
    _allFilter = widget.initialFilter;
    _mineFilter = widget.initialFilter;
    _tabs = TabController(length: widget.facultyOnly ? 1 : 4, vsync: this);
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && _pages.hasClients) _pages.jumpToPage(_tabs.index);
    });
    _loadPage(0);
  }

  @override
  void dispose() { _tabs.dispose(); _pages.dispose(); super.dispose(); }

  Future<void> _loadPage(int index) async {
    if (!mounted) return;
    try {
      if (widget.facultyOnly || index == 3) {
        setState(() => _loadingMine = true);
        final v = await _repo.getMyTasks(_id);
        if (mounted) setState(() => _mine = v);
      } else if (index == 0 && _admin) {
        setState(() => _loadingAll = true);
        final v = await _repo.getAllTasks(_id);
        if (mounted) setState(() => _all = v);
      } else if (index == 1 && _admin) {
        setState(() => _loadingDaily = true);
        final v = await _repo.getDailyTasks(_id);
        if (mounted) setState(() => _daily = v);
      }
      if (_admin && _faculty.isEmpty) {
        final v = await _repo.getFacultyList();
        if (mounted) setState(() => _faculty = v);
      }
    } catch (e) {
      if (mounted) _message(readableError(e));
    } finally {
      if (mounted) setState(() { _loadingAll = false; _loadingDaily = false; _loadingMine = false; });
    }
  }

  List<FacultyTaskModel> _filter(List<FacultyTaskModel> source, String filter) => source.where((t) {
    switch (filter) {
      case 'Pending': return !t.isCompleted;
      case 'Completed': return t.isCompleted;
      case 'Overdue': return t.isOverdue;
      case 'Due Today': return t.isDueToday;
      default: return true;
    }
  }).toList();

  void _message(String value) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));

  Future<void> _toggle(FacultyTaskModel task) async {
    try {
      await _repo.updateTaskStatus(task.id, !task.isCompleted);
      await _reloadCurrent();
    } catch (e) { _message(readableError(e)); }
  }

  Future<void> _reloadCurrent() async {
    await _loadPage(widget.facultyOnly ? 0 : _tabs.index);
    if (_admin) {
      try {
        final a = await _repo.getAllTasks(_id), d = await _repo.getDailyTasks(_id);
        if (mounted) setState(() { _all = a; _daily = d; });
      } catch (_) {}
    }
  }

  Future<void> _delete(FacultyTaskModel task) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete task?'), content: const Text('This task will be permanently deleted.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
    ));
    if (ok != true) return;
    try { await _repo.deleteTask(task.id, _id); await _reloadCurrent(); }
    catch (e) { _message(readableError(e)); }
  }

  Future<void> _reassign(FacultyTaskModel task) async {
    if (_faculty.isEmpty) { _message('Faculty list is unavailable.'); return; }
    FocusManager.instance.primaryFocus?.unfocus();
    final selected = await showDialog<FacultyModel>(context: context, builder: (ctx) => SimpleDialog(
      title: const Text('Reassign task'),
      children: _faculty.map((f) => SimpleDialogOption(
        onPressed: () => Navigator.pop(ctx, f), child: Text('${f.name} (${f.facultyId})'),
      )).toList(),
    ));
    if (selected == null) return;
    try {
      await _repo.reassignTask(taskId: task.id, facultyId: selected.facultyId, facultyName: selected.name);
      await _reloadCurrent();
    } catch (e) { _message(readableError(e)); }
  }

  Future<void> _edit(FacultyTaskModel task) async {
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => TaskAssignmentScreen(loginFacultyId: _id, task: task),
    ));
    if (result == true) {
      _message('Task updated successfully');
      await _reloadCurrent();
    }
  }

  Future<void> _assign() async {
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => TaskAssignmentScreen(loginFacultyId: _id),
    ));
    if (result == true) { _message('Task assigned successfully'); await _loadPage(0); await _loadPage(1); await _loadPage(3); }
  }

  Widget _taskList(List<FacultyTaskModel> tasks, bool loading, String filter, ValueChanged<String> onFilter, {required bool checklist}) {
    final filtered = _filter(tasks, filter);
    if (checklist && widget.initialTaskId != null) {
      filtered.sort((a, b) {
        final aTarget = a.id.toString() == widget.initialTaskId;
        final bTarget = b.id.toString() == widget.initialTaskId;
        if (aTarget == bTarget) return 0;
        return aTarget ? -1 : 1;
      });
    }
    final counts = [
      ('Pending', tasks.where((t) => !t.isCompleted).length),
      ('Completed', tasks.where((t) => t.isCompleted).length),
      ('Overdue', tasks.where((t) => t.isOverdue).length),
      ('Due Today', tasks.where((t) => t.isDueToday).length),
    ];
    return RefreshIndicator(
      onRefresh: _reloadCurrent,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          childAspectRatio: 1.9,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          children: staggered([
            for (final c in counts)
              _StatTile(
                label: c.$1,
                count: c.$2,
                selected: filter == c.$1,
                onTap: () => onFilter(filter == c.$1 ? 'All' : c.$1),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final v in const ['All', 'Pending', 'Completed', 'Overdue', 'Due Today'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(v),
                    selected: filter == v,
                    showCheckmark: false,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                      color: filter == v ? Colors.white : AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      onFilter(v);
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (loading) const SkeletonList(count: 3, shrinkWrap: true)
        else if (filtered.isEmpty) const Padding(
          padding: EdgeInsets.only(top: 20),
          child: AnimatedEmptyState(
            icon: Icons.task_alt_rounded,
            title: 'Nothing here',
            message: 'No tasks found for this filter.',
          ),
        )
        else ...staggered(filtered.map((t) {
          final isNotificationTarget = checklist &&
              widget.initialTaskId != null &&
              t.id.toString() == widget.initialTaskId;
          final p = t.priority.toLowerCase();
          final accent = t.isCompleted
              ? AppColors.success
              : t.isOverdue
                  ? AppColors.error
                  : p.contains('high')
                      ? const Color(0xFFE08A1E)
                      : AppTones.royal;
          Widget info(IconData icon, String text) => Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 16, color: AppTones.periwinkle),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: const TextStyle(color: AppColors.textPrimary, height: 1.3))),
            ]),
          );
          return AnimatedContainer(
            duration: AppMotion.medium,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isNotificationTarget ? AppColors.primary : AppTones.haze,
                width: isNotificationTarget ? 2 : 1.2,
              ),
              boxShadow: AppTones.depth(0.8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(width: 6, color: accent),
                  Expanded(child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (isNotificationTarget)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: AppTones.haze, borderRadius: BorderRadius.circular(12)),
                          child: const Text('Opened from notification',
                            style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12)),
                        ),
                      Row(children: [
                        Expanded(child: Text('${t.facultyName} (${t.facultyId})',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary, fontSize: 16))),
                        if (checklist) _CheckBubble(done: t.isCompleted, onTap: () => _toggle(t)),
                      ]),
                      const SizedBox(height: 4),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        _Tag(t.taskType, AppTones.royal),
                        _Tag(t.priority, accent),
                        if (t.isCompleted) const _Tag('Completed', AppColors.success)
                        else if (t.isOverdue) const _Tag('Overdue', AppColors.error)
                        else if (t.isDueToday) const _Tag('Due today', Color(0xFFE08A1E)),
                      ]),
                      info(Icons.class_rounded, 'Class: ${t.className}'),
                      info(Icons.qr_code_rounded, 'Test Code: ${t.testCode.isEmpty ? '-' : t.testCode}'),
                      info(Icons.menu_book_rounded, 'Subject: ${t.subjectName.isEmpty ? '-' : t.subjectName}'),
                      if (t.totalTestNote.isNotEmpty) info(Icons.sticky_note_2_rounded, 'No. of notes: ${t.totalTestNote}'),
                      if (t.otherTasks.isNotEmpty) info(Icons.checklist_rounded, 'Other tasks: ${t.otherTasks}'),
                      info(Icons.event_rounded, 'Due: ${t.dueDateLabel ?? 'No due date'}'),
                      if (t.assignedBy.isNotEmpty) Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Assigned by: ${t.assignedBy}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      ),
                      if (_admin && !checklist) Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(spacing: 4, children: [
                          TextButton.icon(onPressed: () => _edit(t), icon: const Icon(Icons.edit_rounded, size: 18), label: const Text('Edit')),
                          TextButton.icon(onPressed: () => _reassign(t), icon: const Icon(Icons.swap_horiz_rounded, size: 18), label: const Text('Reassign')),
                          TextButton.icon(onPressed: () => _delete(t), icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red), label: const Text('Delete', style: TextStyle(color: Colors.red))),
                        ]),
                      ),
                    ]),
                  )),
                ]),
              ),
            ),
          );
        }).toList(), start: 4),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.facultyOnly ? const ['My Task Checklist'] : _titles;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(title: const Text('Tasks'), backgroundColor: AppColors.surface, foregroundColor: AppColors.primary,
        bottom: widget.facultyOnly ? null : TabBar(controller: _tabs, isScrollable: true, tabAlignment: TabAlignment.start,
          labelColor: AppColors.primary, unselectedLabelColor: AppColors.textSecondary, tabs: labels.map((t) => Tab(text: t)).toList())),
      body: PageReveal(child: widget.facultyOnly
        ? _taskList(_mine, _loadingMine, _mineFilter, (v) => setState(() => _mineFilter = v), checklist: true)
        : PageView(controller: _pages, onPageChanged: (i) { _tabs.animateTo(i); _loadPage(i); }, children: [
            _taskList(_all, _loadingAll, _allFilter, (v) => setState(() => _allFilter = v), checklist: false),
            _taskList(_daily, _loadingDaily, _dailyFilter, (v) => setState(() => _dailyFilter = v), checklist: false),
            ListView(padding: const EdgeInsets.all(16), children: [
              RevealCard(color: AppColors.surface, child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Task Assignment', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primary)),
                const SizedBox(height: 8), const Text('Create and assign weekly or daily tasks to faculty members.'),
                const SizedBox(height: 18), SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _assign, icon: const Icon(Icons.add_task), label: const Text('Assign Task'))),
              ]))),
            ]),
            _taskList(_mine, _loadingMine, _mineFilter, (v) => setState(() => _mineFilter = v), checklist: true),
          ])),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  const _StatTile({required this.label, required this.count, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (label) {
      'Pending' => (Icons.hourglass_top_rounded, AppTones.royal),
      'Completed' => (Icons.task_alt_rounded, AppColors.success),
      'Overdue' => (Icons.warning_amber_rounded, AppColors.error),
      _ => (Icons.today_rounded, const Color(0xFFE08A1E)),
    };
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.medium,
        curve: AppMotion.emphasized,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: selected ? AppTones.header : null,
          color: selected ? null : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Colors.transparent : AppTones.haze, width: 1.2),
          boxShadow: AppTones.depth(selected ? 1.6 : 0.6),
        ),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: selected ? Colors.white.withValues(alpha: 0.18) : color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: selected ? Colors.white : color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CountUp(count, style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.primary)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: selected ? Colors.white70 : AppColors.textSecondary)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
    child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 11.5)),
  );
}

class _CheckBubble extends StatelessWidget {
  final bool done;
  final VoidCallback onTap;
  const _CheckBubble({required this.done, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: done,
      button: true,
      label: done ? 'Mark as pending' : 'Mark as completed',
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.medium,
          curve: Curves.easeOutBack,
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.success : Colors.white,
            border: Border.all(color: done ? AppColors.success : AppTones.periwinkle, width: 2),
          ),
          child: AnimatedSwitcher(
            duration: AppMotion.medium,
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: done
                ? const Icon(Icons.check_rounded, key: ValueKey(1), size: 20, color: Colors.white)
                : const SizedBox(key: ValueKey(0)),
          ),
        ),
      ),
    );
  }
}
