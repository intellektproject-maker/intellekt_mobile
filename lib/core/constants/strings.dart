/// ===========================================================
/// INTELLEKT APP STRINGS
/// ===========================================================
///
/// All application strings should be defined here.
/// Do NOT hardcode strings inside widgets.
///
/// ===========================================================

class AppStrings {
  AppStrings._();

  // ==========================================================
  // App Information
  // ==========================================================

  static const String appName = 'INTELLEKT';

  static const String appTagline =
      'Learn • Connect • Grow';

  static const String appVersion = '1.0.1';

  /// The separate Admissions web app (payments, PDFs, WhatsApp).
  static const String admissionsDashboardUrl = String.fromEnvironment(
    'ADMISSIONS_DASHBOARD_URL',
    defaultValue: 'https://admissions-production-71643f70.up.railway.app',
  );

  // ==========================================================
  // Authentication
  // ==========================================================

  static const String login = 'Login';

  static const String logout = 'Logout';

  static const String forgotPassword = 'Forgot Password?';

  static const String changePassword = 'Change Password';

  static const String rememberMe = 'Remember Me';

  static const String userId = 'User ID';

  static const String password = 'Password';

  static const String confirmPassword = 'Confirm Password';

  static const String currentPassword = 'Current Password';

  static const String newPassword = 'New Password';

  static const String loginSuccess = 'Login Successful';

  static const String loginFailed = 'Invalid User ID or Password';

  static const String sessionExpired =
      'Your session has expired. Please login again.';

  // ==========================================================
  // Buttons
  // ==========================================================

  static const String submit = 'Submit';

  static const String save = 'Save';

  static const String update = 'Update';

  static const String delete = 'Delete';

  static const String cancel = 'Cancel';

  static const String yes = 'Yes';

  static const String no = 'No';

  static const String retry = 'Retry';

  static const String refresh = 'Refresh';

  static const String next = 'Next';

  static const String previous = 'Previous';

  static const String continueText = 'Continue';

  // ==========================================================
  // Navigation
  // ==========================================================

  static const String home = 'Home';

  static const String dashboard = 'Dashboard';

  static const String profile = 'Profile';

  static const String settings = 'Settings';

  static const String notifications = 'Notifications';

  // ==========================================================
  // Student Module
  // ==========================================================

  static const String attendance = 'Attendance';

  static const String marks = 'Marks';

  static const String testSchedule = 'Test Schedule';

  static const String fees = 'Fees';

  static const String requestPdf = 'Request PDF';

  // ==========================================================
  // Faculty Module
  // ==========================================================

  static const String enterMarks = 'Enter Marks';

  static const String postTest = 'Post Test';

  static const String registeredStudents =
      'Registered Students';

  // ==========================================================
  // Admin Module
  // ==========================================================

  static const String studentManagement =
      'Student Management';

  static const String facultyManagement =
      'Faculty Management';

  static const String enquiries = 'Enquiries';

  static const String reports = 'Reports';

  static const String analytics = 'Analytics';

  // ==========================================================
  // Validation Messages
  // ==========================================================

  static const String requiredField =
      'This field is required';

  static const String invalidUserId =
      'Please enter a valid User ID';

  static const String invalidPassword =
      'Please enter a valid password';

  static const String passwordMismatch =
      'Passwords do not match';

  static const String invalidEmail =
      'Please enter a valid email address';

  static const String invalidPhone =
      'Please enter a valid phone number';

  // ==========================================================
  // Network
  // ==========================================================

  static const String noInternet =
      'No Internet Connection';

  static const String serverError =
      'Something went wrong. Please try again later.';

  static const String loading =
      'Loading...';

  static const String pleaseWait =
      'Please wait...';

  // ==========================================================
  // Empty States
  // ==========================================================

  static const String noDataFound =
      'No data available';

  static const String noAttendance =
      'No attendance records found';

  static const String noMarks =
      'No marks available';

  static const String noTests =
      'No tests available';

  // ==========================================================
  // Success Messages
  // ==========================================================

  static const String savedSuccessfully =
      'Saved Successfully';

  static const String updatedSuccessfully =
      'Updated Successfully';

  static const String deletedSuccessfully =
      'Deleted Successfully';

  // ==========================================================
  // Error Messages
  // ==========================================================

  static const String unexpectedError =
      'Unexpected Error';

  static const String unauthorized =
      'Unauthorized Access';

  static const String forbidden =
      'Access Denied';

  static const String pageNotFound =
      'Page Not Found';

  // ==========================================================
  // Logout
  // ==========================================================

  static const String logoutConfirmation =
      'Are you sure you want to logout?';

  // ==========================================================
  // About
  // ==========================================================

  static const String developedBy =
      'Developed by INTELLEKT Team';

  static const String copyright =
      '© 2026 INTELLEKT. All Rights Reserved.';
}