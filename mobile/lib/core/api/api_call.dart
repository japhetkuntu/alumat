import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:dio/dio.dart';

/// Runs a request and returns the `data` of the API's `{code, message, data}` envelope, read with
/// [read]. Any failure becomes an [ApiException].
Future<T> apiCall<T>(
  Future<Response<dynamic>> Function() request,
  T Function(Object? data) read,
) async {
  try {
    final response = await request();
    final body = response.data;
    if (body is! Map<String, dynamic>) {
      throw const ApiException('Unexpected answer from the server.');
    }
    return read(body['data']);
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}

/// For calls whose answer carries nothing the app needs beyond success.
Future<void> apiCallVoid(Future<Response<dynamic>> Function() request) =>
    apiCall<void>(request, (_) {});

Map<String, dynamic> asMap(Object? data) {
  if (data is Map<String, dynamic>) return data;
  throw const ApiException('Unexpected answer from the server.');
}
