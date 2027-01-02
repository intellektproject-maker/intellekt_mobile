import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/core/api/api_client.dart';
import 'package:intellekt_mobile/core/ui/success_feedback.dart';
import 'package:intellekt_mobile/models/login.dart';
import 'package:intellekt_mobile/providers/auth_provider.dart';
import 'package:intellekt_mobile/providers/student/attendance_provider.dart';
import 'package:intellekt_mobile/providers/student/fee_provider.dart';
import 'package:intellekt_mobile/providers/student/marks_provider.dart';
import 'package:intellekt_mobile/providers/student/student_provider.dart';
import 'package:intellekt_mobile/providers/student/test_schedule_provider.dart';
import 'package:intellekt_mobile/providers/student/useful_links_provider.dart';
import 'package:intellekt_mobile/providers/test_batch_provider.dart';
import 'package:intellekt_mobile/screens/faculty/date_change_request_tracking_screen.dart';
import 'package:intellekt_mobile/screens/faculty/enquiry_admission_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_enquiries_requests_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_enter_attendance_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_enter_marks_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_manage_attendance_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_notifications_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_post_test_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_profile.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_student_records_screen.dart';
import 'package:intellekt_mobile/screens/faculty/faculty_tasks_screen.dart';
import 'package:intellekt_mobile/screens/faculty/manage_faculty_screen.dart';
import 'package:intellekt_mobile/screens/faculty/manage_students_screen.dart';
import 'package:intellekt_mobile/screens/faculty/registered_students_screen.dart';
import 'package:intellekt_mobile/screens/faculty/regular_edit_requests_screen.dart';
import 'package:intellekt_mobile/screens/faculty/student_directory_screen.dart';
import 'package:intellekt_mobile/screens/faculty/task_assignment_screen.dart';
import 'package:intellekt_mobile/screens/faculty/test_batch_admin_actions_screen.dart';
import 'package:intellekt_mobile/screens/faculty/test_batch_admin_tests_screen.dart';
import 'package:intellekt_mobile/screens/faculty/test_batch_edit_requests_screen.dart';
import 'package:intellekt_mobile/screens/faculty/test_batch_posted_tests_screen.dart';
import 'package:intellekt_mobile/screens/faculty/test_batch_student_status_screen.dart';
import 'package:intellekt_mobile/screens/faculty/test_batch_students_screen.dart';
import 'package:intellekt_mobile/screens/student/attendance/attendance_screen.dart';
import 'package:intellekt_mobile/screens/student/dashboard/student_dashboard.dart';
import 'package:intellekt_mobile/screens/student/fees/fee_screen.dart';
import 'package:intellekt_mobile/screens/student/marks/marks_screen.dart';
import 'package:intellekt_mobile/screens/student/request_pdf/request_pdf_screen.dart';
import 'package:intellekt_mobile/screens/student/test_schedule/test_schedule_screen.dart';
import 'package:intellekt_mobile/screens/test_batch/test_batch_dashboard.dart';
import 'package:intellekt_mobile/screens/test_batch/test_batch_registration.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

// Opens the pages while every request fails, in three ways. Each page has to
// say the reason and the solution and must never show technical text.
// Nothing goes to the network.

class _SignedIn extends AuthProvider {
  @override
  LoginModel? get user => LoginModel(
        success: true,
        id: '26IA001',
        name: 'QA',
        role: 'student',
        mustResetPassword: false,
      );
}

/// The Test Batch home loads only for a signed-in Test Batch student, and
/// signing in needs Firebase. So the test starts the loading itself.
class _TestBatchHome extends StatefulWidget {
  const _TestBatchHome();

  @override
  State<_TestBatchHome> createState() => _TestBatchHomeState();
}

class _TestBatchHomeState extends State<_TestBatchHome> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<TestBatchProvider>().load('26IAT001'),
    );
  }

  @override
  Widget build(BuildContext context) => const TestBatchDashboard();
}

typedef _Fail = DioException Function(RequestOptions o);

final Map<String, _Fail> _failures = {
  'no internet': (o) => DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
        message: "The connection errored: Failed host lookup: 'example.app'",
      ),
  'server problem': (o) => DioException(
        requestOptions: o,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: o,
          statusCode: 500,
          data: {
            'error': 'relation "marks_v2" does not exist',
            'details': 'SELECT * FROM marks_v2',
          },
        ),
      ),
  'old address': (o) => DioException(
        requestOptions: o,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: o,
          statusCode: 404,
          data: '<!DOCTYPE html><html><body><pre>Cannot GET ${o.path}</pre>',
        ),
      ),
};

final RegExp _technical = RegExp(
  r'exception|dio|stack ?trace|http|status code|select \*|relation|html|'
  r"cannot get|host lookup|\bnull\b|subtype|type '|\.dart",
  caseSensitive: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

  // The attendance page listens to the phone's connection.
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
    (_) async => null,
  );

  late _Fail fail;
  setUpAll(() {
    ApiClient().dio.interceptors.insert(
          0,
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.reject(fail(options)),
          ),
        );
  });

  final pages = <String, Widget Function()>{
    'student dashboard': () => const StudentDashboard(),
    'student marks': () => const MarksScreen(rollNo: '26IA001'),
    'student attendance': () => const AttendanceScreen(),
    'student fees': () => const FeeScreen(rollNo: '26IA001'),
    'student tests': () => const TestScheduleScreen(rollNo: '26IA001'),
    'date change requests': () => const RequestPdfScreen(rollNo: '26IA001'),
    'test batch home': () => const _TestBatchHome(),
    'test batch registration': () =>
        const TestBatchRegistrationScreen(rollNo: '26IAT001'),
    'notifications': () =>
        const FacultyNotificationsScreen(facultyId: 'IG015'),
    'teacher profile': () => const FacultyProfile(facultyId: 'IG015'),
    'tasks': () => const FacultyTasksScreen(facultyId: 'IG001'),
    'assign task': () => const TaskAssignmentScreen(loginFacultyId: 'IG001'),
    'enter attendance': () =>
        const FacultyEnterAttendanceScreen(facultyId: 'IG015'),
    'manage attendance': () =>
        const FacultyManageAttendanceScreen(facultyId: 'IG001'),
    'student records': () =>
        const FacultyStudentRecordsScreen(facultyId: 'IG001'),
    'post test': () => const FacultyPostTestScreen(facultyId: 'IG001'),
    'registered students': () => const RegisteredStudentsScreen(),
    'edit requests': () => const RegularEditRequestsScreen(userId: 'IG001'),
    'manage staff': () => const ManageFacultyScreen(adminId: 'IG001'),
    'manage students': () => const ManageStudentsScreen(userId: 'IG001'),
    'student list': () => const StudentDirectoryScreen(userId: 'IG001'),
    'enquiries': () => const FacultyEnquiriesRequestsScreen(adminId: 'IG001'),
    'admission': () => const EnquiryAdmissionScreen(
          enquiry: {'id': 1, 'student_name': 'QA TEST'},
          admissionToken: 'qa',
          adminId: 'IG001',
        ),
    'date change tracking': () =>
        const DateChangeRequestTrackingScreen(adminId: 'IG001'),
    'test batch students': () => const TestBatchStudentsScreen(adminId: 'IG001'),
    'test batch tests': () => const TestBatchAdminTestsScreen(adminId: 'IG001'),
    'test batch posted tests': () =>
        const TestBatchPostedTestsScreen(facultyId: 'IG001'),
    'test batch edit requests': () =>
        const TestBatchEditRequestsScreen(userId: 'IG001'),
    'test batch status': () =>
        const TestBatchStudentStatusScreen(
          adminId: 'IG001',
          initialCategory: 'Registered',
          detailOnly: true,
        ),
    for (var tab = 0; tab < 2; tab++)
      'test batch admin tab $tab': () =>
          TestBatchAdminActionsScreen(adminId: 'IG001', initialTabIndex: tab),
  };

  String shown(WidgetTester t) => t
      .widgetList<RichText>(find.byType(RichText, skipOffstage: false))
      .map((w) => w.text.toPlainText())
      .join('\n');

  Future<void> open(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _SignedIn()),
        ChangeNotifierProvider(create: (_) => StudentProvider()),
        ChangeNotifierProvider(create: (_) => TestScheduleProvider()),
        ChangeNotifierProvider(create: (_) => AttendanceProvider()),
        ChangeNotifierProvider(create: (_) => MarksProvider()),
        ChangeNotifierProvider(create: (_) => FeeProvider()),
        ChangeNotifierProvider(create: (_) => UsefulLinksProvider()),
        ChangeNotifierProvider(create: (_) => TestBatchProvider()),
      ],
      child: MaterialApp.router(
        builder: (_, child) => FeedbackScaffoldMessenger(child: child!),
        routerConfig: GoRouter(
          routes: [GoRoute(path: '/', builder: (_, __) => page)],
        ),
      ),
    ));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  void expectClear(WidgetTester t) {
    final text = shown(t);
    expect(text, contains('Reason'), reason: text);
    expect(text, contains('Solution'), reason: text);
    expect(_technical.allMatches(text).map((m) => m[0]), isEmpty, reason: text);
    expect(t.takeException(), isNull);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  for (final failure in _failures.entries) {
    group(failure.key, () {
      for (final page in pages.entries) {
        testWidgets(page.key, (t) async {
          fail = failure.value;
          await open(t, page.value());
          expectClear(t);
          await close(t);
        });
      }

      // These two pages ask the server only after a tap.
      testWidgets('enter marks', (t) async {
        fail = failure.value;
        await open(t, const FacultyEnterMarksScreen(facultyId: 'IG001'));
        await t.enterText(find.byType(TextField).first, 'C10M80FT2');
        await t.tap(find.text('Load students'));
        await t.pump(const Duration(seconds: 2));
        expectClear(t);
        await close(t);
      });
      testWidgets('test batch attendance', (t) async {
        fail = failure.value;
        await open(
          t,
          const TestBatchAdminActionsScreen(
            adminId: 'IG001',
            initialTabIndex: 2,
          ),
        );
        await t.tap(find.text('Load registered students'));
        await t.pump(const Duration(seconds: 2));
        expectClear(t);
        await close(t);
      });
    });
  }
}
