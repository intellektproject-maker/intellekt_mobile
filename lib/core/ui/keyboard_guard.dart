import 'package:flutter/material.dart';

/// Keeps the keyboard closed when a dialog, bottom sheet, date picker or
/// pop-up menu closes.
///
/// When such a pop-up route closes, Flutter gives focus back to whatever had
/// it before, often a search box, and the keyboard jumps up again. This
/// observer clears that restored focus right after any pop-up route closes,
/// on every page, so no page has to remember to do it.
class KeyboardGuardObserver extends NavigatorObserver {
  void _afterPopup(Route<dynamic> route) {
    if (route is! PopupRoute) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _afterPopup(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _afterPopup(route);
}
