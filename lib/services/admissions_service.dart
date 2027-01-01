import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/api/api_client.dart';

/// Thrown when the admin must log in to Genie Campus again.
class AdmissionsLogInAgain implements Exception {
  const AdmissionsLogInAgain();

  @override
  String toString() => 'Please log in to Genie Campus again.';
}

/// Reads the Admissions dashboard, view only, through the Genie Campus mobile
/// server.
///
/// The main admins get [token] when they log in, so there is no second login.
/// This client has no request logger, so the token is never printed.
class AdmissionsService {
  AdmissionsService({Dio? dio})
      : dio = dio ??
            Dio(BaseOptions(
              baseUrl: ApiClient.baseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 40),
              headers: {'Accept': 'application/json'},
            ));

  static final AdmissionsService instance = AdmissionsService();

  final Dio dio;

  /// Set at login and cleared at logout. Empty means "log in again".
  String token = '';

  /// Called when the server sends a newer token, so that it can be saved.
  Future<void> Function(String token)? onTokenRenewed;

  bool get isReady => token.isNotEmpty;

  /// Reads one page: overview, students, students/ROLL, payments, receipts,
  /// groups or systems.
  Future<Map<String, dynamic>> read(
    String path, {
    String query = '',
    int page = 1,
  }) async {
    final used = token;
    final data = await _get<dynamic>(path, queryParameters: {
      if (page > 1) 'page': page,
      if (query.trim().isNotEmpty) 'q': query.trim(),
    });
    if (data is! Map) {
      throw Exception('The server sent an unexpected answer. Try again.');
    }
    final renewed = (data['renewed_token'] ?? '').toString();
    // Ignore it if the admin logged out or in again in the meantime.
    if (renewed.isNotEmpty && token == used) {
      token = renewed;
      await onTokenRenewed?.call(renewed);
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Uint8List> readPdf(String documentId) async {
    final data = await _get<List<int>>(
      'pdf/${Uri.encodeComponent(documentId)}',
      responseType: ResponseType.bytes,
    );
    return Uint8List.fromList(data ?? const []);
  }

  Future<T?> _get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    ResponseType? responseType,
  }) async {
    final used = token;
    if (used.isEmpty) throw const AdmissionsLogInAgain();
    try {
      final response = await dio.get<T>(
        '/admin/admissions/$path',
        queryParameters: queryParameters,
        options: Options(
          headers: {'Authorization': 'Bearer $used'},
          responseType: responseType,
        ),
      );
      return response.data;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        if (token == used) token = '';
        throw const AdmissionsLogInAgain();
      }
      rethrow;
    }
  }
}
