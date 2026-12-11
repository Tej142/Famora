import 'package:dio/dio.dart';

/// Structured error parsed from the Flask API `{"error": {"code", "message"}}`.
class ApiException implements Exception {
  final String code;
  final String message;
  final int? statusCode;

  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
  });

  factory ApiException.fromDio(DioException err) {
    final res = err.response;
    final data = res?.data;
    if (data is Map<String, dynamic> && data['error'] is Map<String, dynamic>) {
      final errorMap = data['error'] as Map<String, dynamic>;
      return ApiException(
        code: (errorMap['code'] as String?) ?? 'api_error',
        message: (errorMap['message'] as String?) ?? 'Request failed.',
        statusCode: res?.statusCode,
      );
    }

    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.connectionError) {
      return const ApiException(
        code: 'network_error',
        message: 'Could not reach the server. Check your connection and try again.',
      );
    }

    return ApiException(
      code: 'unexpected_error',
      message: err.message ?? 'Something went wrong. Please try again.',
      statusCode: res?.statusCode,
    );
  }

  @override
  String toString() => message;
}
