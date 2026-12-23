import 'package:flutter/material.dart';

import 'widgets.dart';

/// Which 3D object stands for which tile icon. Icons not listed keep their
/// flat badge.
final Map<IconData, Object3DKind> tileObjects = {
  Icons.assignment_outlined: Object3DKind.clipboard,
  Icons.calendar_month_outlined: Object3DKind.calendar,
  Icons.assignment_turned_in_outlined: Object3DKind.calendar,
  Icons.assignment_turned_in_rounded: Object3DKind.calendar,
  Icons.edit_calendar_outlined: Object3DKind.calendar,
  Icons.manage_accounts_outlined: Object3DKind.people,
  Icons.groups_outlined: Object3DKind.people,
  Icons.groups_rounded: Object3DKind.people,
  Icons.people_alt_outlined: Object3DKind.cap,
  Icons.rule_outlined: Object3DKind.pencil,
  Icons.edit_note_outlined: Object3DKind.pencil,
  Icons.app_registration_rounded: Object3DKind.pencil,
  Icons.app_registration_outlined: Object3DKind.pencil,
  Icons.event_repeat_outlined: Object3DKind.clock,
  Icons.description_outlined: Object3DKind.clock,
  Icons.analytics_outlined: Object3DKind.bars,
  Icons.groups_2_outlined: Object3DKind.idCard,
  Icons.badge_outlined: Object3DKind.idCard,
  Icons.dashboard_customize_outlined: Object3DKind.gears,
  Icons.menu_book_rounded: Object3DKind.books,
  Icons.menu_book_outlined: Object3DKind.books,
  Icons.account_balance_wallet_outlined: Object3DKind.coins,
  Icons.checklist_outlined: Object3DKind.check,
  Icons.task_alt_rounded: Object3DKind.check,
  Icons.mark_email_unread_outlined: Object3DKind.envelope,
  Icons.notifications_active_rounded: Object3DKind.bell,
  Icons.notifications_outlined: Object3DKind.bell,
  Icons.notifications_none_rounded: Object3DKind.bell,
  Icons.emoji_events_rounded: Object3DKind.trophy,
  Icons.quiz_rounded: Object3DKind.target,
};

Widget? tileObject(IconData icon, Color tint) {
  final kind = tileObjects[icon];
  if (kind == null) return null;
  return Object3DIcon(kind, size: 52);
}
