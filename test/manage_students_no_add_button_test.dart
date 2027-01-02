import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/core/api/api_client.dart';
import 'package:intellekt_mobile/screens/faculty/manage_students_screen.dart';
import 'package:intellekt_mobile/screens/faculty/student_directory_screen.dart';

// Students are added with the enquiry form only, so no student page may offer
// an Add Student button. Nothing here goes to the network.
void main() {
  setUpAll(() {
    ApiClient().dio.interceptors.insert(
      0,
      InterceptorsWrapper(onRequest: (options, handler) {
        final Object data = switch (options.path) {
          '/subjects' => [
              {'subject_id': 1, 'subject_name': 'Maths'},
            ],
          '/students' => [
              {
                'roll_no': '26IA900',
                'name': 'QA TEST',
                'class': '10',
                'board': 'CBSE',
                'batch': 'Regular Batch',
              },
            ],
          _ => {'students': []},
        };
        handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: data),
        );
      }),
    );
  });

  Future<void> open(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(1080, 4800);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: page));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('Manage Students: list and edit stay, no Add Student', (t) async {
    await open(t, const ManageStudentsScreen(userId: 'IG001'));
    expect(find.text('QA TEST'), findsOneWidget);
    expect(find.text('Add Student'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('new student list: no Add Student', (t) async {
    await open(t, const StudentDirectoryScreen(userId: 'IG001'));
    expect(find.text('QA TEST'), findsOneWidget);
    expect(find.text('Add Student'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
