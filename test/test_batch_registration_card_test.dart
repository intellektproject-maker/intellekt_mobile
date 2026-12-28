import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/core/api/api_client.dart';
import 'package:intellekt_mobile/screens/test_batch/registration_window.dart';
import 'package:intellekt_mobile/screens/test_batch/test_batch_registration.dart';

// The registration screen with a fake server: every request is answered
// here, nothing goes to the network.
String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}T00:00:00.000Z';

Map<String, dynamic> _test(
  String code, {
  required DateTime open,
  required DateTime close,
  required DateTime writingClose,
  bool registered = false,
}) =>
    {
      'test_code': code,
      'subject_name': 'Physics',
      'duration_minutes': 90,
      'total_marks': '35.00',
      'portion': 'Unit 1',
      'chapter': '1',
      'status': 'Scheduled',
      'application_open_date': _day(open),
      'application_close_date': _day(close),
      'writing_close_date': _day(writingClose),
      'writing_date': null,
      'is_registered': registered,
      'is_completed': false,
      'is_lapsed': false,
      'is_absent': false,
      'registered_writing_date':
          registered ? _day(DateTime.now().add(const Duration(days: 5))) : null,
      'registered_slot_start': registered ? '17:30:00' : null,
      'registered_slot_end': registered ? '19:00:00' : null,
    };

void main() {
  final today = indiaToday();
  var tests = <Map<String, dynamic>>[];
  final posts = <String>[];

  setUpAll(() {
    ApiClient().dio.interceptors.insert(
      0,
      InterceptorsWrapper(onRequest: (options, handler) {
        if (options.path.contains('/test-batch/student-tests/')) {
          handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: {'tests': tests},
          ));
        } else if (options.method == 'POST' &&
            options.path.endsWith('/register')) {
          posts.add(options.path);
          handler.resolve(Response(
            requestOptions: options,
            statusCode: 201,
            data: {'message': 'Registration completed.'},
          ));
        } else {
          handler.resolve(
              Response(requestOptions: options, statusCode: 200, data: {}));
        }
      }),
    );
  });

  setUp(posts.clear);

  Future<void> settle(WidgetTester t, [int ms = 1500]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester t, String category,
      {Size size = const Size(1080, 2340)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: TestBatchRegistrationScreen(
        rollNo: 'QA1',
        subjectFilter: 'Physics',
        categoryFilter: category,
      ),
    ));
    await settle(t, 2500);
  }

  testWidgets('open test: button on the closed card, registration is sent',
      (t) async {
    tests = [
      _test('S12P35QA1',
          open: today.subtract(const Duration(days: 30)),
          close: today,
          writingClose: today.add(const Duration(days: 20))),
    ];
    await show(t, 'Yet to Register');
    expect(find.text('Register for Test'), findsOneWidget);
    expect(find.text('Available'), findsOneWidget);
    expect(find.textContaining('Marks:'), findsNothing); // card still closed

    await t.tap(find.text('Register for Test'));
    await settle(t);
    expect(find.text('Confirm Registration'), findsOneWidget);
    await t.tap(find.byType(RadioListTile<String>).first);
    await settle(t, 500);
    await t.ensureVisible(find.text('Confirm Registration'));
    await t.tap(find.text('Confirm Registration'));
    await settle(t, 2500);
    expect(posts, ['/test-batch/tests/S12P35QA1/register']);
    expect(t.takeException(), isNull);
  });

  testWidgets('opening the card shows the details and still one button',
      (t) async {
    tests = [
      _test('S12P35QA2',
          open: today.subtract(const Duration(days: 30)),
          close: today.add(const Duration(days: 30)),
          writingClose: today.add(const Duration(days: 35))),
    ];
    await show(t, 'Yet to Register');
    await t.tap(find.textContaining('S12P35QA2'));
    await settle(t);
    expect(find.textContaining('Marks:'), findsOneWidget);
    expect(find.text('Register for Test'), findsOneWidget);
  });

  testWidgets('registered test: no button, status stays Registered',
      (t) async {
    tests = [
      _test('S12P35QA3',
          open: today.subtract(const Duration(days: 30)),
          close: today.add(const Duration(days: 30)),
          writingClose: today.add(const Duration(days: 35)),
          registered: true),
    ];
    await show(t, 'Registered');
    expect(find.text('Registered'), findsWidgets);
    expect(find.text('Register for Test'), findsNothing);
  });

  testWidgets('not open yet: message instead of the button', (t) async {
    tests = [
      _test('S12P35QA4',
          open: today.add(const Duration(days: 5)),
          close: today.add(const Duration(days: 30)),
          writingClose: today.add(const Duration(days: 35))),
    ];
    await show(t, 'Yet to Register');
    expect(find.text('Register for Test'), findsNothing);
    expect(find.textContaining('Registration for this test opens on'),
        findsOneWidget);
  });

  testWidgets('closed: message instead of the button', (t) async {
    tests = [
      _test('S12P35QA5',
          open: today.subtract(const Duration(days: 30)),
          close: today.subtract(const Duration(days: 1)),
          writingClose: today.add(const Duration(days: 5))),
    ];
    await show(t, 'Yet to Register');
    expect(find.text('Register for Test'), findsNothing);
    expect(find.textContaining('Registration for this test closed on'),
        findsOneWidget);
  });

  testWidgets('small screen: no overflow', (t) async {
    tests = [
      _test('S12P70FT1-T15-LONG-CODE',
          open: today.subtract(const Duration(days: 30)),
          close: today.add(const Duration(days: 30)),
          writingClose: today.add(const Duration(days: 35))),
      _test('S12P35QA6',
          open: today.add(const Duration(days: 5)),
          close: today.add(const Duration(days: 30)),
          writingClose: today.add(const Duration(days: 35))),
    ];
    await show(t, 'Yet to Register', size: const Size(960, 1707)); // 320 x 569 dp, a small phone
    expect(find.text('Register for Test'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
