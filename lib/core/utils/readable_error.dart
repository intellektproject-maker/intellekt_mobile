import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:dio/dio.dart';

/// Turns an error into a short sentence a person can read.
///
/// Server errors show the server's own message when it sends one, instead
/// of the long technical text of the HTTP library.
String readableError(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['error'] ?? data['message'] ?? data['detail'];
      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString().trim();
      }
    }
    if (data is String) {
      final text = data.trim();
      if (text.isNotEmpty && text.length < 200 && !text.startsWith('<')) {
        return text;
      }
    }
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return 'Could not connect. Please check your internet and try again.';
      default:
        break;
    }
    final status = error.response?.statusCode;
    if (status == 401 || status == 403) {
      return 'You do not have permission to do this.';
    }
    if (status == 404) return 'Not found. Please refresh and try again.';
    if (status != null && status >= 500) {
      return 'The server had a problem. Please try again in a moment.';
    }
    return 'Something went wrong. Please check the details and try again.';
  }
  return readableError(error);
}
