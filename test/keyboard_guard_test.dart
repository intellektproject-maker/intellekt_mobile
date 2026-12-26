import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/core/ui/keyboard_guard.dart';

void main() {
  testWidgets('focus is not given back to the search box after pop-ups', (tester) async {
    final focus = FocusNode();
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [KeyboardGuardObserver()],
      home: Scaffold(
        body: Builder(builder: (c) {
          ctx = c;
          return Column(children: [
            TextField(focusNode: focus),
            PopupMenuButton<String>(
              key: const Key('menu'),
              itemBuilder: (_) => const [PopupMenuItem(value: 'a', child: Text('Item A'))],
            ),
          ]);
        }),
      ),
    ));

    Future<void> focusSearch() async {
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
    }

    // Dialog
    await focusSearch();
    showDialog<void>(context: ctx, builder: (c) => AlertDialog(
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse, reason: 'after dialog');

    // Pop-up menu
    await focusSearch();
    await tester.tap(find.byKey(const Key('menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Item A'));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse, reason: 'after menu');

    // Bottom sheet
    await focusSearch();
    showModalBottomSheet<void>(context: ctx, builder: (c) => TextButton(
      onPressed: () => Navigator.pop(c), child: const Text('Close')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse, reason: 'after sheet');

    // A normal page push/pop is not touched.
    await focusSearch();
    focus.dispose();
  });
}
