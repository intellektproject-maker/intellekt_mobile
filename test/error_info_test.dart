import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:intellekt_mobile/core/ui/success_feedback.dart';
import 'package:intellekt_mobile/core/utils/error_info.dart';
import 'package:intellekt_mobile/core/utils/readable_error.dart';

final RegExp _technical = RegExp(
  r'exception|dioerror|stack ?trace|<html|status code|\bsql\b|[a-z]_[a-z]|'
  r'\bnull\b|subtype|[{}]|econn|undefined|violates|relation "|'
  r'\b[a-z]+[A-Z][a-z]+\b',
);

DioException _answer(int status, Object? data, {String method = 'POST'}) {
  final options = RequestOptions(path: '/x', method: method);
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response:
        Response(requestOptions: options, statusCode: status, data: data),
  );
}

void _expectSimple(ErrorInfo info, String from) {
  for (final text in [info.reason, info.solution]) {
    expect(text.trim(), isNotEmpty, reason: from);
    expect(text, endsWith('.'), reason: from);
    expect(text.length, lessThan(200), reason: from);
    expect(_technical.hasMatch(text), isFalse, reason: '$from -> $text');
  }
}

void main() {
  List<String> lines(String name) => File('test/fixtures/$name')
      .readAsLinesSync()
      .where((line) => line.trim().isNotEmpty)
      .toList();

  test('every message of the servers becomes a reason and a solution', () {
    final messages = lines('server_error_messages.txt');
    expect(messages.length, greaterThan(350));
    for (final message in messages) {
      for (final status in [400, 403, 404, 409, 500]) {
        _expectSimple(
          ErrorInfo.from(_answer(status, {'error': message})),
          '$status $message',
        );
      }
    }
  });

  test('every message of the app becomes a reason and a solution', () {
    for (final message in lines('app_error_messages.txt')) {
      expect(ErrorInfo.isProblem(message), isTrue, reason: message);
      _expectSimple(ErrorInfo.parse(message), message);
    }
  });

  test('good news stays as it is', () {
    for (final message in [
      'PDF export was cancelled. No file was saved.',
      'Test posted successfully.',
      'Attendance saved successfully.',
      'Edit request sent to admin.',
      'Edit permission request sent to the admin. Marks remain locked until approval.',
      'Edit request submitted for admin approval. No changes were applied.',
      'Overall attendance edit is approved.',
      'Overall attendance saved for 3 student(s). Edit access is now closed.',
      'Enquiry moved to Rejected.',
      'All notifications marked as read.',
      'Online payment option will be available soon.',
    ]) {
      expect(ErrorInfo.isProblem(message), isFalse, reason: message);
    }
  });

  test('connection problems', () {
    DioException of(DioExceptionType type, {String method = 'GET'}) =>
        DioException(
          requestOptions: RequestOptions(path: '/x', method: method),
          type: type,
          message: 'SocketException: Failed host lookup',
        );
    expect(ErrorInfo.from(of(DioExceptionType.connectionError)).reason,
        startsWith('No internet'));
    expect(ErrorInfo.from(of(DioExceptionType.receiveTimeout)).solution,
        contains('try again'));
    // Saving may have worked although the answer did not arrive.
    expect(
      ErrorInfo.from(of(DioExceptionType.receiveTimeout, method: 'POST'))
          .solution,
      contains('check if it was saved'),
    );
    expect(ErrorInfo.from(const SocketException('x')).reason,
        startsWith('No internet'));
    expect(ErrorInfo.from(TimeoutException('x')).reason, contains('slow'));
  });

  test('technical errors never reach the person', () {
    for (final error in <Object>[
      _answer(500, {'error': 'relation "marks_v2" does not exist'}),
      _answer(500, {'error': "Cannot read properties of undefined (reading 'x')"}),
      _answer(500, {
        'error': 'Failed to save',
        'details': 'duplicate key value violates unique constraint "pk"',
      }),
      _answer(502, '<html><body>Bad gateway</body></html>'),
      _answer(404, '<!DOCTYPE html><pre>Cannot POST /marks</pre>'),
      _answer(418, null),
      Exception("type 'Null' is not a subtype of type 'String'"),
      StateError('Bad state: No element'),
      const FormatException('Unexpected character'),
      ArgumentError.notNull('rollNo'),
      Exception(''),
    ]) {
      _expectSimple(ErrorInfo.from(error), '$error');
    }
    expect(
      ErrorInfo.from(_answer(404, '<!DOCTYPE html><pre>Cannot POST</pre>'))
          .reason,
      'This app is too old for the server.',
    );
  });

  test('known problems get their own solution', () {
    ErrorInfo of(int status, String message) =>
        ErrorInfo.from(_answer(status, {'error': message}));
    expect(of(401, 'Invalid credentials').reason,
        'The ID or the password is wrong.');
    expect(of(404, 'No registered students found for this test').reason,
        'No student has registered for this test.');
    expect(of(409, 'Test code already exists').solution,
        'Type a different test code.');
    expect(of(400, 'Marks cannot exceed the test maximum for 26IA001').reason,
        contains('26IA001'));
  });

  test('a message keeps its meaning on its way through the app', () {
    final first = readableError(
      _answer(404, {'error': 'Student not found'}),
      title: 'Could not load student',
    );
    expect(readableError(first), first);
    expect(readableError(Exception(first)), first);
    expect(ErrorInfo.parse(first).text, first);
    final joined = ErrorInfo.parse('Could not save: ${readableError(_answer(403, null))}');
    expect(joined.title, 'Could not save');
    expect(joined.reason, 'You do not have permission for this.');
    // The server's own words stay readable for the code.
    expect(
      ErrorInfo.from(_answer(409, {
        'error': 'C10M40C5 has been registered on this day already',
      }), title: 'Could not register').raw,
      startsWith('C10M40C5 has been'),
    );
  });

  Widget app(Widget home) => MaterialApp(
        builder: (_, child) => FeedbackScaffoldMessenger(child: child!),
        home: Scaffold(body: home),
      );

  testWidgets('a pop-up with an error shows reason and solution', (t) async {
    await t.pumpWidget(app(Builder(
      builder: (context) => Column(
        children: [
          for (final text in ['Could not save test: Test code already exists', 'Test posted successfully.'])
            TextButton(
              onPressed: () => ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(text))),
              child: Text('say ${text.length}'),
            ),
        ],
      ),
    )));
    await t.tap(find.byType(TextButton).last);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Test posted successfully.'), findsOneWidget);
    expect(find.byType(ErrorLines), findsNothing);

    // The error does not wait until the older message is gone.
    await t.tap(find.byType(TextButton).first);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ErrorLines), findsOneWidget);
    expect(find.text('Could not save test'), findsOneWidget);
    expect(find.textContaining('This test code is already used.'), findsOneWidget);
    expect(find.textContaining('Type a different test code.'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(find.byType(ErrorLines), findsOneWidget, reason: 'time to read');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the box fits a small screen with big letters', (t) async {
    t.view.physicalSize = const Size(320, 560);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var retried = 0;
    await t.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 560),
          textScaler: TextScaler.linear(1.8),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            child: ErrorNotice(
              'Could not load students: No eligible students found',
              onRetry: () => retried++,
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('Try again'));
    expect(retried, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('an empty page keeps normal text, an error page gets the box',
      (t) async {
    await t.pumpWidget(app(const AnimatedEmptyState(
      title: 'No marks yet',
      message: 'They will appear here after your tests.',
    )));
    expect(find.byType(ErrorNotice), findsNothing);
    await t.pumpWidget(app(AnimatedEmptyState(
      title: 'Could not load marks',
      message: readableError(const SocketException('x')),
    )));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ErrorNotice), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a broken part of a page does not show code', (t) async {
    await t.pumpWidget(const BrokenPart());
    expect(find.textContaining('Go back and open the page again'),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
