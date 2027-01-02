import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/core/api/api_client.dart';
import 'package:intellekt_mobile/core/ui/success_feedback.dart';
import 'package:intellekt_mobile/screens/faculty/student_directory_screen.dart';

// Edit, delete, report and export from the one list of all students. A fake
// server keeps the students in memory, nothing goes to the network.

const _regular = {
  'roll_no': '26IA900',
  'name': 'QA TEST',
  'class': '10',
  'board': 'CBSE',
  'phone': '8220862127',
  'email': 'qa@example.com',
  'school_name': 'QA School',
  'academic_year_from': '2026',
  'academic_year_to': '2027',
};
const _testBatch = {
  'roll_no': '26IAT900',
  'name': 'QA TEST BATCH',
  'class': '12',
  'board': 'State Board',
  'subjects': 'Both',
  'test_series_id': 2,
  'physics_test_series_id': 2,
  'mathematics_test_series_id': 3,
  'academic_year_from': '2026',
  'academic_year_to': '2027',
};

void main() {
  late List<Map<String, dynamic>> regular, testBatch;
  final changes = <RequestOptions>[];
  var failChanges = false, failForm = false;

  setUp(() {
    regular = [Map.of(_regular)];
    testBatch = [Map.of(_testBatch)];
    changes.clear();
    failChanges = failForm = false;
  });

  setUpAll(() {
    ApiClient().dio.interceptors.insert(
      0,
      InterceptorsWrapper(onRequest: (o, handler) {
        void fail() => handler.reject(DioException(
              requestOptions: o,
              type: DioExceptionType.connectionError,
              message: 'The connection errored: Failed host lookup',
            ));
        final roll = o.path.split('/').last;
        final rows = o.path.contains('test-batch') ? testBatch : regular;
        if (o.method != 'GET') {
          changes.add(o);
          if (failChanges) return fail();
          final row = rows.firstWhere((r) => r['roll_no'] == roll);
          if (o.method == 'DELETE') rows.remove(row);
          if (o.method == 'PUT') {
            row['name'] = (o.data as Map)['name'];
          }
        } else if (failForm &&
            (o.path == '/subjects' || o.path == '/test-batch/series')) {
          return fail();
        }
        final Object data = switch (o.path) {
          '/students' => regular,
          '/subjects' => [
              {'subject_id': 1, 'subject_name': 'Maths'},
            ],
          '/test-batch/students' => {'students': testBatch},
          '/test-batch/series' => {
              'series': [
                {'id': 2, 'name': 'Test Series 15'},
                {'id': 3, 'name': 'Test Series 30'},
              ],
            },
          '/students/26IA900' => {
              ..._regular,
              'password': 'kept',
              'total_fee': '100',
              'fee_paid': '40',
              'subjects': [
                {'subject_id': 1},
              ],
            },
          '/test-batch/student/26IAT900' => {
              'student': {
                ..._testBatch,
                'phone': '8220862127',
                'parent_name': 'QA Parent',
                'date_of_birth': '2009-05-04T00:00:00.000Z',
              },
            },
          _ => {'message': 'ok'},
        };
        handler
            .resolve(Response(requestOptions: o, statusCode: 200, data: data));
      }),
    );
  });

  Future<void> wait(WidgetTester t) async {
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 4800);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => FeedbackScaffoldMessenger(child: child!),
      home: const StudentDirectoryScreen(userId: 'IG001'),
    ));
    await wait(t);
  }

  // The regular student is the first card, the Test Batch one the second.
  Future<void> choose(WidgetTester t, String action, {required int card}) async {
    await t.tap(find.byTooltip('Edit or delete').at(card));
    await wait(t);
    await t.tap(find.text(action));
    await wait(t);
  }

  Future<void> end(WidgetTester t) async {
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  testWidgets('edit a regular student', (t) async {
    await open(t);
    await choose(t, 'Edit', card: 0);
    expect(find.text('Edit Student'), findsOneWidget);
    await t.enterText(
        find.widgetWithText(TextFormField, 'Student Name *'), 'QA NEW');
    await t.drag(find.byType(ListView).last, const Offset(0, -5000));
    await wait(t);
    await t.tap(find.text('Save Student'));
    await wait(t);

    expect(changes.single.method, 'PUT');
    expect(changes.single.path, '/students/26IA900');
    final sent = changes.single.data as Map;
    expect(sent['name'], 'QA NEW');
    expect(sent['password'], 'kept');
    expect(sent['fee_paid'], 40);
    expect(sent['subject_ids'], [1]);
    expect(find.text('Edit Student'), findsNothing);
    expect(find.text('QA NEW'), findsOneWidget);
    expect(find.textContaining('updated successfully'), findsOneWidget);
    await end(t);
  });

  testWidgets('edit a Test Batch student and keep the other details',
      (t) async {
    await open(t);
    await choose(t, 'Edit', card: 1);
    expect(find.text('Edit Test Batch Student'), findsOneWidget);
    await t.enterText(
        find.widgetWithText(TextField, 'Student name'), 'QA NEW BATCH');
    await t.ensureVisible(find.text('Save Student'));
    await t.tap(find.text('Save Student'));
    await wait(t);

    expect(changes.single.method, 'PUT');
    expect(changes.single.path, '/test-batch/students/26IAT900');
    final sent = changes.single.data as Map;
    expect(sent['name'], 'QA NEW BATCH');
    expect(sent['physics_test_series_id'], 2);
    expect(sent['mathematics_test_series_id'], 3);
    expect(sent['phone'], '8220862127');
    expect(sent['parent_name'], 'QA Parent');
    expect(sent['date_of_birth'], '2009-05-04');
    expect(find.text('Edit Test Batch Student'), findsNothing);
    expect(find.text('QA NEW BATCH'), findsOneWidget);
    expect(find.textContaining('updated successfully'), findsOneWidget);
    await end(t);
  });

  for (final (card, name, path) in [
    (0, 'QA TEST', '/students/26IA900'),
    (1, 'QA TEST BATCH', '/test-batch/students/26IAT900'),
  ]) {
    testWidgets('delete $name: only after the question', (t) async {
      await open(t);
      await choose(t, 'Delete', card: card);
      await t.tap(find.text('Cancel'));
      await wait(t);
      expect(changes, isEmpty);
      expect(find.text(name), findsOneWidget);

      await choose(t, 'Delete', card: card);
      await t.tap(find.widgetWithText(FilledButton, 'Delete'));
      await wait(t);
      expect(changes.single.method, 'DELETE');
      expect(changes.single.path, path);
      expect(find.text(name), findsNothing);
      expect(find.textContaining('deleted successfully'), findsOneWidget);
      await end(t);
    });

    testWidgets('no internet with $name says reason and solution', (t) async {
      await open(t);
      failChanges = failForm = true;
      for (final action in ['Edit', 'Delete']) {
        await choose(t, action, card: card);
        if (action == 'Delete') {
          await t.tap(find.widgetWithText(FilledButton, 'Delete'));
          await wait(t);
        }
        expect(find.textContaining('Reason', findRichText: true),
            findsOneWidget, reason: action);
        expect(find.textContaining('host lookup', findRichText: true),
            findsNothing);
        expect(find.text(name), findsOneWidget);
        await t.pump(const Duration(seconds: 10));
        await wait(t);
      }
      await end(t);
    });
  }

  testWidgets('closing the edit form changes nothing', (t) async {
    await open(t);
    for (final card in [0, 1]) {
      await choose(t, 'Edit', card: card);
      await t.binding.handlePopRoute();
      await wait(t);
      expect(find.text('Save Student'), findsNothing);
      expect(find.text('QA TEST'), findsOneWidget);
    }
    expect(changes, isEmpty);
    // The list works again: no hidden page is left above it.
    await choose(t, 'Edit', card: 0);
    expect(find.text('Edit Student'), findsOneWidget);
    await end(t);
  });

  testWidgets('export and report stay', (t) async {
    await open(t);
    await t.tap(find.byTooltip('Export regular students'));
    await wait(t);
    expect(find.text('Export as PDF'), findsOneWidget);
    expect(find.text('Export for Excel (CSV)'), findsOneWidget);
    await t.binding.handlePopRoute();
    await wait(t);
    await t.tap(find.byTooltip('Edit or delete').at(1));
    await wait(t);
    expect(find.text('Export Student Report (PDF)'), findsOneWidget);
    await end(t);
  });
}
