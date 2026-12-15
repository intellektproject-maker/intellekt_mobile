import 'package:dio/dio.dart';
import '../../core/api/api_client.dart';

class DateChangeRequestService {
  DateChangeRequestService._();
  static final Dio _dio = ApiClient().dio;

  static Future<Map<String, dynamic>> getStudentCount(String rollNo) async {
    try {
      final response = await _dio.get('/student-date-change-count/$rollNo');
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw Exception(e.response?.data?['error'] ?? 'Unable to load request count');
    }
  }

  static Future<List<Map<String, dynamic>>> getSubjects(String adminId) async {
    try {
      final response = await _dio.get(
        '/admin/date-change-request-subjects',
        queryParameters: {'admin_id': adminId},
      );
      final rows = (response.data['subjects'] as List? ?? []);
      return rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on DioException catch (e) {
      throw Exception(e.response?.data?['error'] ?? 'Unable to load subjects');
    }
  }

  static Future<List<Map<String, dynamic>>> getClasses() async {
    try {
      final response = await _dio.get('/classes');
      final rows = response.data as List? ?? [];
      return rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on DioException catch (e) {
      throw Exception(e.response?.data?['error'] ?? 'Unable to load classes and boards');
    }
  }

  static Future<List<Map<String, dynamic>>> searchStudents({
    required String adminId,
    required int subjectId,
    String? name,
    String? studentClass,
    String? board,
  }) async {
    try {
      final query = <String, dynamic>{
        'admin_id': adminId,
        'subject_id': subjectId,
      };
      if ((name ?? '').trim().isNotEmpty) {
        query['name'] = name!.trim();
      } else {
        query['class'] = studentClass;
        query['board'] = board;
      }
      final response = await _dio.get(
        '/admin/date-change-request-students',
        queryParameters: query,
      );
      final rows = (response.data['students'] as List? ?? []);
      return rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on DioException catch (e) {
      throw Exception(e.response?.data?['error'] ?? 'Unable to search students');
    }
  }

  static Future<Map<String, dynamic>> increment({
    required String adminId,
    required String rollNo,
  }) async {
    try {
      final response = await _dio.post(
        '/admin/date-change-request-count/increment',
        data: {'admin_id': adminId, 'roll_no': rollNo},
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw Exception(e.response?.data?['error'] ?? 'Unable to increment count');
    }
  }
}
