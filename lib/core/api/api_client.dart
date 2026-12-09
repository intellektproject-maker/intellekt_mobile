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
    defaultValue: 'https://test-api-not-configured.invalid',
  );

  // Existing admission and Test Batch student/series management backend.
  static const String admissionApiBaseUrl = String.fromEnvironment(
    'ADMISSION_API_BASE_URL',
    defaultValue: 'https://intellektdashboard-production-65aed1fa.up.railway.app',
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
    return normalized == '/enquiries' ||
        normalized.startsWith('/enquiries/') ||
        normalized == '/student-count' ||
        normalized == '/subjects' ||
        normalized == '/test-batch/series' ||
        normalized == '/test-batch/tests' ||
        normalized.startsWith('/test-batch/mark-entry/') ||
        isTestMarkEntry ||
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
).hasMatch(normalized) ||
        normalized.startsWith('/test-batch/record-edit-requests');
  }

  static bool _usesAdmissionApi(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return normalized == '/enquiries' ||
        normalized.startsWith('/enquiries/') ||
        normalized == '/student-count' ||
        normalized == '/subjects' ||
        normalized == '/test-batch/series' ||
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
).hasMatch(normalized) ||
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
).hasMatch(normalized) ||
        normalized.startsWith('/test-batch/record-edit-requests');
  }

  static bool _usesAdmissionApi(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return normalized == '/enquiries' ||
        normalized.startsWith('/enquiries/') ||
        normalized == '/student-count' ||
        normalized == '/subjects' ||
        normalized == '/test-batch/series' ||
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
