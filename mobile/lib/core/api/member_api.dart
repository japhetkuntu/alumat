import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'member_api.g.dart';

/// One page of a list, as the API returns it.
class Paged<T> {
  const Paged({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.totalCount,
  });

  factory Paged.fromJson(Object? data, T Function(Map<String, dynamic>) item) {
    final json = asMap(data);
    return Paged(
      items: (json['results'] as List<dynamic>? ?? const [])
          .map((e) => item(e as Map<String, dynamic>))
          .toList(),
      page: (json['pageIndex'] as num?)?.toInt() ?? 1,
      totalPages: (json['totalPages'] as num?)?.toInt() ?? 0,
      totalCount: (json['totalCount'] as num?)?.toInt() ?? 0,
    );
  }

  final List<T> items;
  final int page;
  final int totalPages;
  final int totalCount;

  bool get hasMore => page < totalPages;
}

/// Calls to the signed-in member's institution. Each feature's repository builds on this.
class MemberApi {
  const MemberApi(this._dio);

  final Dio _dio;

  Future<T> get<T>(String path, T Function(Object? data) read, {Map<String, Object?>? query}) =>
      apiCall(() => _dio.get<dynamic>(path, queryParameters: _clean(query)), read);

  Future<T> post<T>(String path, T Function(Object? data) read, {Object? body}) =>
      apiCall(() => _dio.post<dynamic>(path, data: body), read);

  Future<T> put<T>(String path, T Function(Object? data) read, {Object? body}) =>
      apiCall(() => _dio.put<dynamic>(path, data: body), read);

  Future<void> delete(String path) => apiCallVoid(() => _dio.delete<dynamic>(path));

  static Map<String, Object?>? _clean(Map<String, Object?>? query) =>
      query == null ? null : (Map.of(query)..removeWhere((_, v) => v == null || v == ''));
}

/// Rebuilt when the member switches community, and everything that watches it reloads with it.
@Riverpod(keepAlive: true)
MemberApi memberApi(Ref ref) => MemberApi(ref.watch(memberClientProvider));

/// The API of any saved account, not only the one being shown.
@Riverpod(keepAlive: true)
MemberApi accountApi(Ref ref, InstitutionSummary institution) =>
    MemberApi(ref.watch(accountClientProvider(institution)));

/// Reads a list field that may be missing.
List<T> listOf<T>(Object? value, T Function(Map<String, dynamic>) item) =>
    (value as List<dynamic>? ?? const []).map((e) => item(e as Map<String, dynamic>)).toList();
