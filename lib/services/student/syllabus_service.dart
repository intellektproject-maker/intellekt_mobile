import 'package:dio/dio.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_routes.dart';
import '../../core/utils/error_info.dart';

class SyllabusService {
  SyllabusService._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: ApiClient.admissionApiBaseUrl,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      responseType: ResponseType.json,
      headers: {'Accept': 'application/json'},
    ),
  );

  static Future<List<Map<String, dynamic>>> getSyllabus() async {
    try {
      final response = await _dio.get(ApiRoutes.syllabus);
      if (response.data is! List) {
        throw Exception('Invalid syllabus response.');
      }
      return List<Map<String, dynamic>>.from(response.data);
    } on DioException catch (e) {
      throw ErrorInfo.from(e, title: 'Could not load syllabus');
    }
  }
}
