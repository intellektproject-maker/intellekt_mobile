import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/core/ui/login_welcome.dart';

Widget _app({bool reduce = false}) => MediaQuery(
      data: MediaQueryData(size: const Size(360, 780), disableAnimations: reduce),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          child: Stack(children: const [
            Positioned.fill(child: ColoredBox(color: Color(0xFFF7F9FC))),
            Positioned.fill(child: LoginWelcomeLayer()),
          ]),
        ),
      ),
    );

void main() {
  setUp(() => TestWidgetsFlutterBinding.ensureInitialized());

  test('first name', () {
    expect(loginWelcomeFirstName('UMA GURUPRASAD'), 'Uma');
    expect(loginWelcomeFirstName('  '), '');
  });

  for (final c in {
    'name': 'UMA GURUPRASAD',
    'long': 'Venkatasubramaniankrishnamoorthyraghavendran Iyer',
    'none': '',
  }.entries) {
    testWidgets('frames ${c.key}', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_app());
      LoginWelcome.play(c.value, const Offset(180, 600));
      await tester.pump();
      for (final f in [0.15, 0.5, 0.85]) {
        await tester.pump(Duration(milliseconds: (1200 * f).round()) -
            (f == 0.15 ? Duration.zero : Duration.zero));
        await expectLater(find.byType(RepaintBoundary).first,
            matchesGoldenFile('goldens/welcome_${c.key}_$f.png'));
        // reset back to 0 then step to next absolute point
        LoginWelcome.play(c.value, const Offset(180, 600));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();
      expect(find.byType(ModalBarrier), findsNothing);
      expect(find.textContaining('Welcome'), findsNothing);
      addTearDown(tester.view.reset);
    });
  }

  testWidgets('skipped when animations are off', (tester) async {
    await tester.pumpWidget(_app(reduce: true));
    LoginWelcome.play('Uma', null);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ModalBarrier), findsNothing);
  });

  testWidgets('text shown mid-way', (tester) async {
    await tester.pumpWidget(_app());
    LoginWelcome.play('UMA GURUPRASAD', null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Welcome, Uma'), findsOneWidget);
    expect(find.byType(ModalBarrier), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Welcome, Uma'), findsNothing);
  });
}
