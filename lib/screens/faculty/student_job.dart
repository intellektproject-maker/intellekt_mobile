import 'package:flutter/material.dart';

import '../../core/constants/colors.dart';
import '../../core/ui/motion.dart';

/// One thing to do for a student that was picked in the student list
/// (`StudentDirectoryScreen`). The list opens the regular or the Test Batch
/// student page for this job only: the page shows its edit form, its delete
/// question or its export, and closes again. So every form exists only once.
enum StudentJob { edit, delete, report, export }

/// Opens [page] over the list and says if something was changed or deleted.
Future<bool> openStudentJob(BuildContext context, Widget page) async {
  final changed = await Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => page,
    ),
  );
  return changed ?? false;
}

/// What the page shows while it works: the list stays visible behind it.
class StudentJobView extends StatelessWidget {
  const StudentJobView({super.key, required this.busy, this.locked = false});

  final bool busy;

  /// No going back while a delete is on its way, else the list keeps the
  /// student that is gone.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    if (!busy) return const SizedBox.expand();
    return PopScope(
      canPop: !locked,
      child: const Material(
        type: MaterialType.transparency,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.all(Radius.circular(20)),
              boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 24)],
            ),
            child: Padding(padding: EdgeInsets.all(24), child: AppLoader()),
          ),
        ),
      ),
    );
  }
}
