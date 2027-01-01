import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intellekt_mobile/core/api/api_client.dart';
import 'package:intellekt_mobile/core/constants/strings.dart';
import 'package:intellekt_mobile/models/admission_status.dart';
import 'package:intellekt_mobile/models/login.dart';
import 'package:intellekt_mobile/providers/auth_provider.dart';
import 'package:intellekt_mobile/routes/app_router.dart';
import 'package:intellekt_mobile/routes/app_routes.dart';
import 'package:intellekt_mobile/screens/faculty/admission_status_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_profile.dart';
import 'package:intellekt_mobile/services/admissions_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Every request is answered here; nothing goes to the network.

Map<String, dynamic> _row({
  String roll = '27IA003',
  String name = 'Asha R',
  String? document = 'doc-1',
  String? fee = 'Acknowledgement Issued',
  String? contact = 'Saved to Google Contacts',
  String? pdf = 'read',
  String? group = 'api_accepted',
}) =>
    {
      'ia_number': roll,
      'student_name': name,
      'class_grade': '12',
      'board': 'State Board',
      'academic_year': '27-28',
      'agreed_fee': 25000.0,
      'paid_amount': 18000.0,
      'documind_document_id': document,
      'documind_receipt_no': null,
      'fee_verification_status': fee,
      'contact_sync_status': contact,
      'whatsapp_pdf_status': pdf,
      'whatsapp_group_invite_status': group,
    };

class _FakeAdmissions {
  final requests = <RequestOptions>[];
  String role = 'admin';
  bool rejectLogin = false;
  bool expired = false;
  bool offline = false;
  int? total;
  List<Map<String, dynamic>> rows = [_row()];

  late final AdmissionsService service = AdmissionsService(
    dio: Dio(BaseOptions(baseUrl: 'https://admissions.test/api/v1'))
      ..interceptors.add(InterceptorsWrapper(onRequest: _answer)),
  );

  void _answer(RequestOptions o, RequestInterceptorHandler handler) {
    requests.add(o);
    void fail(int code) => handler.reject(DioException(
          requestOptions: o,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: o,
            statusCode: code,
            data: {'detail': 'Invalid credentials'},
          ),
        ));
    if (offline) {
      handler.reject(DioException(
          requestOptions: o, type: DioExceptionType.connectionError));
    } else if (o.path == '/auth/login') {
      if (rejectLogin) return fail(401);
      handler.resolve(Response(
        requestOptions: o,
        statusCode: 200,
        data: {'access_token': 'token-1', 'role': role},
      ));
    } else {
      if (expired) return fail(401);
      handler.resolve(Response(
        requestOptions: o,
        statusCode: 200,
        data: {'items': rows, 'total': total ?? rows.length},
      ));
    }
  }
}

class _SignedInUser extends AuthProvider {
  _SignedInUser(this.id);
  final String id;

  @override
  bool get isInitialized => true;
  @override
  bool get isLoggedIn => true;
  @override
  bool get isStudent => user!.isStudent;
  @override
  bool get isFaculty => user!.isFaculty;
  @override
  bool get isRegularStudent => user!.isRegularStudent;
  @override
  LoginModel? get user => LoginModel(
        success: true,
        id: id,
        name: 'Test',
        role: id.startsWith('IA') ? 'student' : 'faculty',
        mustResetPassword: false,
      );
}

Future<void> _settle(WidgetTester t, [int ms = 1500]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void _phone(WidgetTester t, {double width = 1080, double height = 2340}) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

void main() {
  group('step labels', () {
    List<String> labels(Map<String, dynamic> row) => AdmissionStatus.fromJson(row)
        .steps
        .map((s) => '${s.label}/${s.level.name}')
        .toList();

    test('a finished student is all done', () {
      expect(labels(_row()),
          ['Created/done', 'Saved/done', 'Read/done', 'Sent/done']);
      expect(AdmissionStatus.fromJson(_row()).allDone, isTrue);
    });

    test('missing values show as waiting, never as done', () {
      expect(
        labels(_row(
            document: null, fee: null, contact: null, pdf: null, group: null)),
        everyElement('Waiting/waiting'),
      );
    });

    test('problems are shown in plain words', () {
      expect(
        labels(_row(
          fee: 'Acknowledgement Queued (Retry Pending)',
          contact: 'Failed',
          pdf: 'failed_permanent',
          group: 'pending_group_configuration',
        )),
        [
          'Waiting, will retry/waiting',
          'Failed/failed',
          'Failed, not retrying/failed',
          'No group link/attention',
        ],
      );
      expect(labels(_row(pdf: 'skipped_opted_out'))[2],
          'Parent opted out/attention');
      expect(labels(_row(pdf: 'some_new_status'))[2],
          'some new status/attention');
    });
  });

  group('status screen', () {
    Future<void> open(WidgetTester t, _FakeAdmissions fake,
        {double width = 1080}) async {
      _phone(t, width: width);
      await t.pumpWidget(
          MaterialApp(home: AdmissionStatusScreen(service: fake.service)));
      await _settle(t, 300);
    }

    Future<void> signIn(WidgetTester t) async {
      await t.enterText(find.byType(TextField).at(0), 'admin');
      await t.enterText(find.byType(TextField).at(1), 'pw');
      await t.tap(find.text('Sign in'));
      await _settle(t);
    }

    testWidgets('asks for the Admissions login, then lists students',
        (t) async {
      final fake = _FakeAdmissions();
      await open(t, fake);
      expect(find.text('Sign in to Admissions'), findsOneWidget);
      expect(fake.requests, isEmpty);

      await signIn(t);
      expect(find.text('Asha R'), findsOneWidget);
      expect(find.text('All done'), findsOneWidget);
      for (final s in ['PDF', 'Google Contact', 'WhatsApp', 'Group invite']) {
        expect(find.text(s), findsOneWidget);
      }
      expect(fake.requests.last.headers['Authorization'], 'Bearer token-1');
      // Read only: nothing but the login is ever posted.
      expect(fake.requests.where((r) => r.method != 'GET').map((r) => r.path),
          ['/auth/login']);
    });

    testWidgets('wrong password and non-admin logins are refused', (t) async {
      final fake = _FakeAdmissions()..rejectLogin = true;
      await open(t, fake);
      await signIn(t);
      expect(find.text('Wrong Admissions username or password.'),
          findsOneWidget);

      fake
        ..rejectLogin = false
        ..role = 'counselor';
      await signIn(t);
      expect(find.text('Use the Admissions admin login.'), findsOneWidget);
      expect(fake.service.isSignedIn, isFalse);
    });

    testWidgets('an expired login returns to the sign in form', (t) async {
      final fake = _FakeAdmissions();
      await open(t, fake);
      await signIn(t);
      fake.expired = true;
      await t.tap(find.byTooltip('Refresh'));
      await _settle(t);
      expect(find.text('Asha R'), findsNothing);
      expect(find.text('Please sign in to Admissions again.'), findsOneWidget);
    });

    testWidgets('a failed refresh keeps the list and says so', (t) async {
      final fake = _FakeAdmissions();
      await open(t, fake);
      await signIn(t);
      fake.offline = true;
      await t.tap(find.byTooltip('Refresh'));
      await _settle(t);
      expect(find.text('Asha R'), findsOneWidget);
      expect(find.textContaining('Could not connect'), findsOneWidget);
    });

    testWidgets('search and load more send the right request', (t) async {
      final fake = _FakeAdmissions()..total = 2;
      await open(t, fake);
      await signIn(t);
      fake.rows = [_row(roll: '27IA004', name: 'Bala K')];
      await t.tap(find.text('Load more'));
      await _settle(t);
      expect(fake.requests.last.queryParameters['page'], 2);
      expect(find.text('Asha R'), findsOneWidget);
      expect(find.text('Bala K'), findsOneWidget);

      await t.enterText(find.byType(TextField), 'bala');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await _settle(t);
      expect(fake.requests.last.queryParameters['q'], 'bala');
      expect(fake.requests.last.queryParameters['page'], 1);
      expect(find.text('Asha R'), findsNothing);
    });

    testWidgets('no overflow on a small phone', (t) async {
      final fake = _FakeAdmissions()
        ..rows = [
          _row(
            name: 'A very long student name that needs more than one line',
            pdf: 'failed_permanent',
            group: 'pending_group_configuration',
          ),
        ];
      await open(t, fake, width: 960);
      await signIn(t);
      expect(t.takeException(), isNull);
    });
  });

  group('admin only', () {
    final opened = <String>[];

    setUpAll(() {
      SharedPreferences.setMockInitialValues({});
      ApiClient().dio.interceptors.insert(
            0,
            InterceptorsWrapper(
              onRequest: (o, handler) => handler.resolve(Response(
                requestOptions: o,
                statusCode: 200,
                data: o.path.contains('facult') && !o.path.contains('task')
                    ? <String, dynamic>{'faculty_id': 'IG001', 'name': 'Test'}
                    : <dynamic>[],
              )),
            ),
          );
    });

    setUp(() {
      opened.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          if (call.method == 'launch') {
            opened.add((call.arguments as Map)['url'].toString());
          }
          return true;
        },
      );
    });

    Future<void> showProfile(WidgetTester t, String id) async {
      // Wide, because the test font is much wider than the real one.
      _phone(t, width: 3000, height: 8000);
      await t.pumpWidget(MaterialApp(home: FacultyProfile(facultyId: id)));
      await _settle(t, 3000);
      expect(find.text('Attendance'), findsOneWidget);
    }

    testWidgets('admin sees both cards and the button opens Admissions',
        (t) async {
      await showProfile(t, 'IG001');
      expect(find.text('Admission Status'), findsOneWidget);
      await t.tap(find.text('Admissions Dashboard'));
      await _settle(t, 500);
      expect(opened, [AppStrings.admissionsDashboardUrl]);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('faculty do not see them', (t) async {
      await showProfile(t, 'IG003');
      expect(find.text('Admission Status'), findsNothing);
      expect(find.text('Admissions Dashboard'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    for (final (id, allowed) in [
      ('IG001', true),
      ('IG002', true),
      ('IG003', false),
    ]) {
      testWidgets('status page for $id: ${allowed ? 'open' : 'blocked'}',
          (t) async {
        _phone(t, width: 3000, height: 8000);
        final auth = _SignedInUser(id);
        final GoRouter router = AppRouter.createRouter(auth);
        addTearDown(router.dispose);
        // Skip the splash screen: it needs Firebase.
        router.go(AppRoutes.facultyAdmissionStatus);
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp.router(routerConfig: router),
        ));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.byType(AdmissionStatusScreen),
            allowed ? findsOneWidget : findsNothing);
        await t.pumpWidget(const SizedBox());
      });
    }
  });
}
