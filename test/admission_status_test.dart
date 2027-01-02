import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intellekt_mobile/core/api/api_client.dart';
import 'package:intellekt_mobile/models/admission_status.dart';
import 'package:intellekt_mobile/models/login.dart';
import 'package:intellekt_mobile/providers/auth_provider.dart';
import 'package:intellekt_mobile/repositories/auth_repository.dart';
import 'package:intellekt_mobile/routes/app_router.dart';
import 'package:intellekt_mobile/routes/app_routes.dart';
import 'package:intellekt_mobile/screens/auth/change_password.dart';
import 'package:intellekt_mobile/screens/faculty/admissions_dashboard_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_profile.dart';
import 'package:intellekt_mobile/services/admissions_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Every request is answered here; nothing goes to the network.

Map<String, dynamic> _row({
  String roll = '27IA003',
  String name = 'Asha R',
  bool hasPdf = true,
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
      'has_pdf': hasPdf,
      'fee_verification_status': fee,
      'contact_sync_status': contact,
      'whatsapp_pdf_status': pdf,
      'whatsapp_group_invite_status': group,
    };

const _pages = <String, Map<String, dynamic>>{
  'overview': {
    'metrics': {
      'total_students': 3,
      'paid_students': 1,
      'total_agreed_fees': 200000,
      'total_collected': 125000,
      'total_outstanding': 75000,
      'overdue_payments': 1,
      'failed_workflows': 2,
    },
    'monthly': [
      {'month': 'Jan 2027', 'admissions': 3, 'collected': 125000},
    ],
    'by_board': [
      {'board': 'CBSE', 'students': 3, 'agreed': 200000, 'collected': 125000},
    ],
    'by_class': [],
    'upcoming_dues': [
      {
        'ia_number': '27IA003',
        'student_name': 'Asha R',
        'class_grade': '12',
        'board': 'CBSE',
        'balance_fee': 7000,
        'next_due_date': '2027-01-10',
        'due_status': 'Upcoming',
      },
    ],
    'alerts': [
      {
        'ia_number': '27IA009',
        'student_name': null,
        'previous_fee_paid': 9000,
        'last_seen_fee_paid': 4000,
        'last_verified_status': 'decreased_fee_paid',
      },
    ],
    'last_checked_at': '2027-01-01T10:00:00Z',
  },
  'students/27IA003': {
    'student': {
      'ia_number': '27IA003',
      'student_name': 'Asha R',
      'parent_name': 'Ravi K',
      'parent_phone_masked': '+91******3210',
      'agreed_fee': 25000,
      'paid_amount': 18000,
      'balance_fee': 7000,
    },
    'contact_status': 'Saved to Google Contacts',
    'batch_group': null,
    'group_invite': {
      'status': 'pending_group_configuration',
      'sent_at': '2027-01-01T10:00:00Z',
      'problem': null,
    },
    'payments': [_payment],
    'messages': [
      {
        'template_name': 'payment_acknowledgement',
        'status': 'failed',
        'created_at': '2027-01-01T10:00:00Z',
        'problem': 'Not on WhatsApp',
      },
    ],
    'alerts': [
      {'last_verified_status': 'Acknowledgement Issued'},
    ],
    'timeline': [
      {'workflow_name': 'contact_sync', 'status': 'success'},
    ],
  },
  'payments': {
    'items': [_payment],
    'total': 1,
    'alerts': [],
  },
  'receipts': {
    'items': [
      {
        'ia_number': '27IA003',
        'student_name': 'Asha R',
        'documind_document_id': 'doc-123',
        'documind_receipt_no': 'ACK-1',
        'document_type_label': 'Payment Acknowledgement',
        'doc_status': 'Approval Pending',
        'latest_payment_amount': 18000,
      },
    ],
    'queue': [
      {'ia_number': '27IA004', 'status': 'Failed', 'retry_count': 3},
    ],
  },
  'groups': {
    'items': [
      {
        'group_name': 'CBSE 10 Group',
        'board': 'CBSE',
        'class_grade': '10',
        'batch': '27-28',
        'is_active': true,
        'has_link': false,
      },
    ],
  },
  'systems': {
    'items': [
      {'name': 'Google Contacts', 'status': 'Connected'},
    ],
  },
};

const _payment = {
  'ia_number': '27IA003',
  'student_name': 'Asha R',
  'installment_no': 1,
  'amount': 18000,
  'payment_method': 'Cumulative Fee Sync',
  'transaction_ref': 'FEE-ACK-1',
  'payment_date': '2027-01-01T10:00:00Z',
  'verified': true,
  'documind_document_id': 'doc-123',
  'documind_receipt_no': 'ACK-1',
};

class _FakeServer {
  final requests = <RequestOptions>[];
  bool refused = false;
  bool offline = false;
  String? renewedToken;
  int? total;
  List<Map<String, dynamic>> rows = [_row()];

  late final AdmissionsService service = AdmissionsService(
    dio: Dio(BaseOptions(baseUrl: 'https://server.test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: _answer)),
  )..token = 'token-1';

  void _answer(RequestOptions o, RequestInterceptorHandler handler) {
    requests.add(o);
    if (offline || refused) {
      return handler.reject(DioException(
        requestOptions: o,
        type: offline
            ? DioExceptionType.connectionError
            : DioExceptionType.badResponse,
        response:
            offline ? null : Response(requestOptions: o, statusCode: 401),
      ));
    }
    handler.resolve(Response(
      requestOptions: o,
      statusCode: 200,
      data: o.responseType == ResponseType.bytes
          ? <int>[]
          : {
              ..._pages[o.path.split('/admissions/').last] ??
                  {'items': rows, 'total': total ?? rows.length},
              'renewed_token': renewedToken,
            },
    ));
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
            hasPdf: false, fee: null, contact: null, pdf: null, group: null)),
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
    Future<void> open(WidgetTester t, _FakeServer fake,
        {double width = 1080,
        double height = 2340,
        AdmissionsTab tab = AdmissionsTab.students}) async {
      _phone(t, width: width, height: height);
      await t.pumpWidget(
          MaterialApp(home: AdmissionsDashboardScreen(
              service: fake.service, initialTab: tab)));
      await _settle(t);
    }

    testWidgets('opens the list without asking for a login', (t) async {
      final fake = _FakeServer();
      await open(t, fake);
      expect(find.text('Asha R'), findsOneWidget);
      expect(find.text('All done'), findsOneWidget);
      for (final s in ['PDF', 'Google Contact', 'WhatsApp', 'Group invite']) {
        expect(find.text(s), findsOneWidget);
      }
      // Only the search box: no username or password field.
      expect(find.byType(TextField), findsOneWidget);
      final request = fake.requests.single;
      expect(request.method, 'GET');
      expect(request.path, '/admin/admissions/students');
      expect(request.headers['Authorization'], 'Bearer token-1');
    });

    testWidgets('an older login is asked to log in once more', (t) async {
      final fake = _FakeServer()..service.token = '';
      await open(t, fake);
      expect(find.text('Please log in to Genie Campus again'), findsOneWidget);
      expect(find.text('Log out now'), findsOneWidget);
      expect(fake.requests, isEmpty);
    });

    testWidgets('a refused token hides the list', (t) async {
      final fake = _FakeServer();
      await open(t, fake);
      fake.refused = true;
      await t.fling(find.text('Asha R'), const Offset(0, 500), 1500);
      await _settle(t);
      expect(find.text('Asha R'), findsNothing);
      expect(find.text('Please log in to Genie Campus again'), findsOneWidget);
    });

    testWidgets('a failed refresh keeps the list and says so', (t) async {
      final fake = _FakeServer();
      await open(t, fake);
      fake.offline = true;
      await t.fling(find.text('Asha R'), const Offset(0, 500), 1500);
      await _settle(t);
      expect(find.text('Asha R'), findsOneWidget);
      expect(find.textContaining('No internet connection'), findsOneWidget);
      expect(find.textContaining('Turn on mobile data'), findsOneWidget);
    });

    testWidgets('search and load more send the right request', (t) async {
      final fake = _FakeServer()..total = 2;
      await open(t, fake);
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
      expect(fake.requests.last.queryParameters['page'], isNull);
      expect(find.text('Asha R'), findsNothing);
    });

    testWidgets('overview shows the totals and what needs attention',
        (t) async {
      final fake = _FakeServer();
      await open(t, fake, tab: AdmissionsTab.overview, height: 6000);
      expect(find.text('₹1,25,000'), findsWidgets);
      expect(find.text('63% of ₹2,00,000'), findsOneWidget);
      expect(find.text('Fees due'), findsOneWidget);
      expect(find.text('The fee paid went down. Please check it.'),
          findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a student opens with fees, messages and history', (t) async {
      final fake = _FakeServer();
      await open(t, fake);
      await t.tap(find.text('Asha R'));
      await _settle(t);
      expect(fake.requests.last.path, '/admin/admissions/students/27IA003');
      expect(find.text('+91******3210'), findsOneWidget);
      for (final text in ['No group link', 'Not on WhatsApp', 'Contact sync']) {
        await t.scrollUntilVisible(find.textContaining(text), 300,
            scrollable: find.byType(Scrollable).last);
      }
      // This fee was fine, so it is not shown as a payment to check.
      expect(find.text('Acknowledgement Issued'), findsNothing);
      expect(t.takeException(), isNull);
    });

    for (final (tab, texts) in const [
      (AdmissionsTab.payments, ['Asha R', '₹18,000', 'Verified', 'Open PDF']),
      (
        AdmissionsTab.receipts,
        ['27IA004', 'Tried 3 times', 'Approval Pending', 'Open PDF']
      ),
      (
        AdmissionsTab.settings,
        ['CBSE 10 Group', 'Missing', 'Google Contacts', 'Connected']
      ),
    ]) {
      testWidgets('${tab.label} shows its details', (t) async {
        final fake = _FakeServer();
        await open(t, fake, tab: tab, width: 960);
        for (final text in texts) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        expect(fake.requests.map((r) => r.method).toSet(), {'GET'});
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('no overflow on a small phone', (t) async {
      final fake = _FakeServer()
        ..rows = [
          _row(
            name: 'A very long student name that needs more than one line',
            pdf: 'failed_permanent',
            group: 'pending_group_configuration',
          ),
        ];
      await open(t, fake, width: 960);
      expect(t.takeException(), isNull);
    });
  });

  group('token', () {
    const key = 'student_login_session';
    const storage = FlutterSecureStorage();
    final admissions = AdmissionsService.instance;
    String session(String id, String token) => jsonEncode({
          'success': true,
          'id': id,
          'role': 'faculty',
          'must_reset_password': false,
          'admission_token': token,
        });

    test('is restored, renewed, saved and cleared at logout', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({key: session('IG001', 'old')});
      final auth = AuthProvider();
      while (!auth.isInitialized) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(admissions.token, 'old');

      final fake = _FakeServer()
        ..renewedToken = 'new'
        ..service.onTokenRenewed = admissions.onTokenRenewed;
      await fake.service.read('overview');
      expect(fake.service.token, 'new');
      expect(jsonDecode((await storage.read(key: key))!)['admission_token'],
          'new');

      await auth.logout();
      expect(admissions.token, isEmpty);
      expect(await storage.read(key: key), isNull);
    });

    test('a session saved by an older app still opens, without a token', () {
      final user = LoginModel.fromJson(
          {'success': true, 'id': 'IG001', 'role': 'faculty'});
      expect(user.isAdmin, isTrue);
      expect(user.admissionToken, isEmpty);
    });
  });

  test('changing a password sends the current one', () async {
    RequestOptions? sent;
    final dio = ApiClient().dio;
    final capture = InterceptorsWrapper(onRequest: (o, handler) {
      sent = o;
      handler.resolve(Response(requestOptions: o, statusCode: 200, data: {}));
    });
    dio.interceptors.insert(0, capture);
    addTearDown(() => dio.interceptors.remove(capture));
    await AuthRepository().changePassword(
      id: 'IG001',
      role: 'faculty',
      currentPassword: 'old-pw',
      newPassword: 'new-pw',
    );
    expect(sent!.path, '/reset-password');
    expect(sent!.data['currentPassword'], 'old-pw');
  });

  testWidgets('the change password page asks for the current one', (t) async {
    _phone(t);
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _SignedInUser('IG001'),
      child: const MaterialApp(home: ChangePasswordScreen()),
    ));
    await _settle(t);
    expect(find.text('Current Password'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  group('admin only', () {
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

    Future<void> showProfile(WidgetTester t, String id) async {
      // Wide, because the test font is much wider than the real one.
      _phone(t, width: 3000, height: 8000);
      await t.pumpWidget(MaterialApp(home: FacultyProfile(facultyId: id)));
      await _settle(t, 3000);
      expect(find.text('Attendance'), findsOneWidget);
    }

    testWidgets('admin sees both cards', (t) async {
      await showProfile(t, 'IG001');
      expect(find.text('Admission Status'), findsOneWidget);
      expect(find.text('Admissions Dashboard'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('faculty do not see them', (t) async {
      await showProfile(t, 'IG003');
      expect(find.text('Admission Status'), findsNothing);
      expect(find.text('Admissions Dashboard'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    for (final (id, path, allowed) in [
      ('IG001', AppRoutes.facultyAdmissionStatus, true),
      ('IG002', AppRoutes.facultyAdmissionsDashboard, true),
      ('IG003', AppRoutes.facultyAdmissionStatus, false),
      ('IG003', AppRoutes.facultyAdmissionsDashboard, false),
    ]) {
      testWidgets('$path for $id: ${allowed ? 'open' : 'blocked'}',
          (t) async {
        _phone(t, width: 3000, height: 8000);
        final auth = _SignedInUser(id);
        final GoRouter router = AppRouter.createRouter(auth);
        addTearDown(router.dispose);
        // Skip the splash screen: it needs Firebase.
        router.go(path);
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp.router(routerConfig: router),
        ));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.byType(AdmissionsDashboardScreen),
            allowed ? findsOneWidget : findsNothing);
        await t.pumpWidget(const SizedBox());
      });
    }
  });
}
