import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'core/ui/login_welcome.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:go_router/go_router.dart';

import 'core/theme/app_theme.dart';
import 'core/ui/error_notice.dart';
import 'core/ui/success_feedback.dart';
import 'providers/auth_provider.dart';
import 'providers/student/student_provider.dart';
import 'providers/student/test_schedule_provider.dart';
import 'providers/student/attendance_provider.dart';
import 'providers/student/marks_provider.dart';
import 'providers/student/fee_provider.dart';
import 'providers/student/useful_links_provider.dart';
import 'providers/test_batch_provider.dart';
import 'routes/app_router.dart';
import 'services/app_update_service.dart';
import 'services/push_notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(
    RemoteMessage message,
    ) async {
  await Firebase.initializeApp();
  await PushNotificationService.storeBackgroundNotification(message);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  FirebaseMessaging.onBackgroundMessage(
    firebaseMessagingBackgroundHandler,
  );

  await PushNotificationService.instance.initialize();

  GoogleFonts.config.allowRuntimeFetching = false;

  // If one part of a page breaks, show what to do instead of a grey box.
  // While developing, the full technical error stays.
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const BrokenPart();
  }

  final authProvider = AuthProvider();
  final router = AppRouter.createRouter(authProvider);

  PushNotificationService.instance.attachNavigation(
    router: router,
    authProvider: authProvider,
  );

  runApp(
    IntellektApp(
      authProvider: authProvider,
      router: router,
    ),
  );
  AppUpdateService.instance.start(router);
}

class IntellektApp extends StatelessWidget {
  final AuthProvider authProvider;
  final GoRouter router;

  const IntellektApp({
    super.key,
    required this.authProvider,
    required this.router,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(
          value: authProvider,
        ),
        ChangeNotifierProvider(
          create: (_) => StudentProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => TestScheduleProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => AttendanceProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => MarksProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => FeeProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => UsefulLinksProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => TestBatchProvider(),
        ),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        title: 'INTELLEKT',
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => FeedbackScaffoldMessenger(
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              const Positioned.fill(child: LoginWelcomeLayer()),
            ],
          ),
        ),
      ),
    );
  }
}
