import 'package:dio/dio.dart';

import '../core/constants/strings.dart';
import '../models/admission_status.dart';

/// Thrown when the Admissions app needs the admin to sign in (again).
class AdmissionsSignInRequired implements Exception {
  const AdmissionsSignInRequired();

  @override
  String toString() => 'Please sign in to Admissions again.';
}

class AdmissionStatusPage {
  final List<AdmissionStatus> items;
  final int total;

  const AdmissionStatusPage(this.items, this.total);
}

/// Reads new-student status from the separate Admissions app.
///
/// Admissions has its own admin login. The access token is kept in memory
/// only and is dropped when the app closes or the GenieCampus user logs out.
/// This client has no request logger, so the password is never printed.
class AdmissionsService {
  AdmissionsService({Dio? dio})
      : dio = dio ??
            Dio(BaseOptions(
              baseUrl: '${AppStrings.admissionsDashboardUrl}/api/v1',
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 20),
              headers: {'Accept': 'application/json'},
            ));

  static final AdmissionsService instance = AdmissionsService();

  static const int pageSize = 50;

  final Dio dio;
  String? _token;

  bool get isSignedIn => _token != null;

  void signOut() => _token = null;

  Future<void> signIn(String username, String password) async {
    try {
      final response = await dio.post<dynamic>(
        '/auth/login',
        data: {'username': username.trim(), 'password': password},
      );
      final data = response.data;
      final token = data is Map ? data['access_token']?.toString() ?? '' : '';
      if (token.isEmpty) {
        throw Exception('Admissions did not accept the sign in. Try again.');
      }
      if (data['role'] != 'admin') {
        throw Exception('Use the Admissions admin login.');
      }
      _token = token;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw Exception('Wrong Admissions username or password.');
      }
      rethrow;
    }
  }

  Future<AdmissionStatusPage> fetchStatuses({
    String query = '',
    int page = 1,
  }) async {
    final token = _token;
    if (token == null) throw const AdmissionsSignInRequired();
    try {
      final response = await dio.get<dynamic>(
        '/students',
        queryParameters: {
          'page': page,
          'page_size': pageSize,
          'archived': 'active',
          if (query.trim().isNotEmpty) 'q': query.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final data = response.data;
      if (data is! Map || data['items'] is! List) {
        throw Exception('Admissions sent an unexpected answer. Try again.');
      }
      final items = (data['items'] as List)
          .whereType<Map>()
          .map((row) => AdmissionStatus.fromJson(Map<String, dynamic>.from(row)))
          .toList();
      return AdmissionStatusPage(
        items,
        int.tryParse('${data['total']}') ?? items.length,
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) {
        // Only drop the token that failed, not one from a newer sign in.
        if (_token == token) _token = null;
        throw const AdmissionsSignInRequired();
      }
      rethrow;
    }
  }
}
