import 'package:dio/dio.dart';

import '../core/api/api_client.dart';
import '../core/api/api_routes.dart';
import '../models/login.dart';

class AuthRepository {
  final Dio _dio = ApiClient().dio;

  Future<LoginModel> login({
    required String id,
    required String password,
  }) async {
    try {
      final response = await _dio.post(
        ApiRoutes.login,
        data: {
          "id": id,
          "password": password,
        },
      );

      return LoginModel.fromJson(response.data);
    } on DioException catch (e) {
      final data = e.response?.data;
      final message = data is Map<String, dynamic>
          ? data['error']?.toString()
          : null;
      throw Exception(message ?? 'Unable to sign in. Check your connection.');
    }
  }

  Future<bool> changePassword({
    required String id,
    required String role,
    required String newPassword,
  }) async {
    try {
      // Test Batch students are stored in test_batch_students and must use
      // the dedicated mobile reset endpoint. Keep Regular Student and faculty
      // password-reset routing unchanged.
      final normalizedId = id.trim().toUpperCase();
      final hasAcademicYearTestBatchPrefix = normalizedId.length >= 8 &&
          normalizedId.substring(2, 5) == 'IAT' &&
          normalizedId.substring(0, 2).split('').every(
            (character) => character.compareTo('0') >= 0 && character.compareTo('9') <= 0,
          );
      final isTestBatchStudent = normalizedId.startsWith('IAT') ||
          hasAcademicYearTestBatchPrefix;
      final response = await _dio.put(
        isTestBatchStudent
            ? '/mobile/reset-password'
            : ApiRoutes.resetPassword,
        data: isTestBatchStudent
            ? {
                "id": id,
                "newPassword": newPassword,
              }
            : {
                "id": id,
                "role": role,
                "newPassword": newPassword,
              },
      );

      return response.statusCode == 200;
    } on DioException catch (e) {
      final data = e.response?.data;
      final message = data is Map<String, dynamic>
          ? data['error']?.toString()
          : null;
      throw Exception(message ?? 'Unable to change password.');
    }
  }
}
).hasMatch(normalizedId);
      final response = await _dio.put(
        isTestBatchStudent
            ? '/mobile/reset-password'
            : ApiRoutes.resetPassword,
        data: isTestBatchStudent
            ? {
                "id": id,
                "newPassword": newPassword,
              }
            : {
                "id": id,
                "role": role,
                "newPassword": newPassword,
              },
      );

      return response.statusCode == 200;
    } on DioException catch (e) {
      final data = e.response?.data;
      final message = data is Map<String, dynamic>
          ? data['error']?.toString()
          : null;
      throw Exception(message ?? 'Unable to change password.');
    }
  }
}
