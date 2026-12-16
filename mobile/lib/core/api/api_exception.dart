import 'package:alumunion_app/core/api/connection.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// A failed API call, with a message fit to show the member.
///
/// The API wraps every answer as `{code, message, data, errors}`, and its messages are written for
/// people, so they are shown as they are. Network failures get a message of our own.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.offline = false});

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    if (isConnectionFailure(error)) {
      return const ApiException(
        "You're offline. Check your connection and try again.",
        offline: true,
      );
    }
    if (response == null) {
      return const ApiException("Can't reach the server. Check your connection and try again.");
    }
    final data = response.data;
    final message = data is Map<String, dynamic> ? data['message'] as String? : null;
    return ApiException(
      (message == null || message.trim().isEmpty)
          ? 'Something went wrong. Please try again.'
          : message,
      statusCode: response.statusCode,
    );
  }

  /// What to tell the member about any failure. A failure that is not an [ApiException] is a
  /// bug: it is logged, and the member sees a plain message rather than nothing at all.
  static String messageFor(Object error, [StackTrace? stack]) {
    if (error is ApiException) return error.message;
    debugPrint('Unexpected error: $error\n$stack');
    return 'Something went wrong. Please try again.';
  }

  final String message;
  final int? statusCode;

  /// The request never reached the server.
  final bool offline;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode): $message';
}
