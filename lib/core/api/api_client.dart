import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';

/// Centralized Dio client for INTELLEKT APIs.
class ApiClient {
  ApiClient._internal() {
    _dio = Dio(_baseOptions);
    _initializeInterceptors();
  }

  static final ApiClient _instance = ApiClient._internal();

  factory ApiClient() => _instance;

  late final Dio _dio;

  Dio get dio => _dio;
  Dio get client => _dio;

  // Main mobile backend.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://intellektmobile-production-e2032abe.up.railway.app',
  );

  // Existing admission and Test Batch student/series management backend.
  static const String admissionApiBaseUrl = String.fromEnvironment(
    'ADMISSION_API_BASE_URL',
    defaultValue: 'https://responsible-wonder-production-aea7de41.up.railway.app',
  );

  // Dedicated Test Batch test scheduling and edit-request backend.
  static const String testBatchRegistrationApiBaseUrl = String.fromEnvironment(
    'TEST_BATCH_REGISTRATION_API_BASE_URL',
    defaultValue: 'https://responsible-wonder-production-aea7de41.up.railway.app',
  );

  static bool _usesTestBatchRegistrationApi(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    final parts = normalized.split('/');
    final isTestRegistration = parts.length == 5 &&
        parts[1] == 'test-batch' &&
        parts[2] == 'tests' &&
        parts[3].isNotEmpty &&
        parts[4] == 'register';

    return normalized.startsWith('/test-batch/student-tests/') ||
        isTestRegistration ||
        normalized.startsWith('/test-batch/record-edit-requests');
  }

  static bool _usesAdmissionApi(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    final parts = normalized.split('/');
    final isTestMarkEntry = parts.length == 5 &&
        parts[1] == 'test-batch' &&
        parts[2] == 'tests' &&
        parts[3].isNotEmpty &&
        parts[4] == 'mark-entry';
    // Test Batch mark save: /test-batch/tests/<code>/marks/submit lives on the
    // admission (dashboard) API, like the mark-entry list it saves.
    final isTestMarkSubmit = parts.length == 6 &&
        parts[1] == 'test-batch' &&
        parts[2] == 'tests' &&
        parts[3].isNotEmpty &&
        parts[4] == 'marks' &&
        parts[5] == 'submit';
    // Edit or delete one posted Test Batch test: /test-batch/tests/<id>.
    // Only the admission (dashboard) API has these routes; the mobile API
    // answers 404, so editing or deleting a posted test failed.
    final isTestById = parts.length == 4 &&
        parts[1] == 'test-batch' &&
        parts[2] == 'tests' &&
        parts[3].isNotEmpty;
    final isRegisteredStudents = parts.length == 5 &&
        parts[1] == 'test-batch' &&
        parts[2] == 'tests' &&
        parts[3].isNotEmpty &&
        parts[4] == 'registered-students';

    // Faculty notifications: the inbox list (read and unread, not archived),
    // the archived list, read-all, archive-all and restore all belong to the
    // admission (dashboard) API. The mobile API has no archive routes (404)
    // and its list returns only unread rows, so read ones would vanish.
    final isFacultyNotificationArchive = parts.length >= 3 &&
        parts[1] == 'faculty-notifications' &&
        (parts.length == 3 ||
            (parts.length == 4 && parts[3] == 'archived') ||
            parts[2] == 'read-all' ||
            parts[2] == 'archive-all' ||
            parts[2] == 'restore');

    // Student push tokens are stored by the admission (dashboard) API, which
    // sends student pushes; the mobile API has no /device-token route (404).
    return normalized == '/device-token' ||
        isFacultyNotificationArchive ||
        normalized == '/test-batch/student' ||
        normalized.startsWith('/test-batch/student/') ||
        normalized == '/enquiries' ||
        normalized.startsWith('/enquiries/') ||
        normalized == '/api/enquiry/next-roll-number' ||
        normalized == '/classes' ||
        normalized == '/tests' ||
        normalized == '/students' ||
        normalized.startsWith('/students/') ||
        normalized == '/attendance' ||
        normalized.startsWith('/attendance/') ||
        normalized.startsWith('/regular-mark-entry/') ||
        normalized == '/student-count' ||
        normalized == '/subjects' ||
        normalized == '/test-batch/series' ||
        normalized == '/test-batch/tests' ||
        normalized == '/test-batch/student-status' ||
        normalized.startsWith('/test-batch/student-report/') ||
        normalized == '/test-batch/attendance' ||
        normalized.startsWith('/test-batch/attendance/') ||
        normalized == '/test-batch/attendance-report' ||
        isRegisteredStudents ||
        normalized.startsWith('/test-batch/mark-entry/') ||
        isTestMarkEntry ||
        isTestMarkSubmit ||
        isTestById ||
        normalized.startsWith('/test-batch/students');
  }

  BaseOptions get _baseOptions => BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
        responseType: ResponseType.json,
        contentType: Headers.jsonContentType,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      );

  void _initializeInterceptors() {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (_usesTestBatchRegistrationApi(options.path)) {
            options.baseUrl = testBatchRegistrationApiBaseUrl;
          } else if (_usesAdmissionApi(options.path)) {
            options.baseUrl = admissionApiBaseUrl;
          }
          handler.next(options);
        },
        onResponse: (response, handler) => handler.next(response),
        onError: (error, handler) => handler.next(error),
      ),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        PrettyDioLogger(
          requestHeader: true,
          requestBody: true,
          responseHeader: false,
          responseBody: true,
          error: true,
          compact: true,
          maxWidth: 120,
        ),
      );
    }
  }

  Future<Response> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
  }) async {
    return await _dio.get(endpoint, queryParameters: queryParameters);
  }

  Future<Response> post(
    String endpoint, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
  }) async {
    return await _dio.post(
      endpoint,
      data: data,
      queryParameters: queryParameters,
    );
  }

  Future<Response> put(
    String endpoint, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
  }) async {
    return await _dio.put(
      endpoint,
      data: data,
      queryParameters: queryParameters,
    );
  }

  Future<Response> patch(String endpoint, {dynamic data}) async {
    return await _dio.patch(endpoint, data: data);
  }

  Future<Response> delete(String endpoint, {dynamic data}) async {
    return await _dio.delete(endpoint, data: data);
  }
}
