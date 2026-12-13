import 'package:flutter_test/flutter_test.dart';

import '../../tool/api_contract.dart';

void main() {
  final operations = operationsIn({
    'paths': {
      '/api/v1/events/{id}': {'get': <String, dynamic>{}},
      '/api/v1/events/{eventId}/rsvp': {'delete': <String, dynamic>{}},
      '/api/v1/notificationpreferences': {'get': <String, dynamic>{}, 'put': <String, dynamic>{}},
      '/api/v1/auth/login': {'post': <String, dynamic>{}, 'parameters': <dynamic>[]},
    },
  });

  bool documented(String method, String path) =>
      isDocumented(ApiCall(method, path, 'x.dart:1'), operations);

  test('finds calls with or without type arguments, across lines', () {
    const source = r'''
final a = await dio.get('events/$id');
final b = await dio.post<dynamic>(
  'auth/login',
  data: body,
);
final c = await retry.post<Map<String, dynamic>>("auth/refreshtoken");
await storage.delete(key: _key);
''';
    final calls = callsIn(source, 'f.dart');

    expect(calls.map((c) => '${c.method} ${c.path}'), [
      r'get events/$id',
      'post auth/login',
      'post auth/refreshtoken',
    ]);
    expect(calls[1].location, 'f.dart:2');
  });

  test('matches method and path, with variables standing for one segment', () {
    expect(documented('get', r'events/$id'), isTrue);
    expect(documented('get', r'events/${event.id}'), isTrue);
    expect(documented('delete', r'events/$eventId/rsvp'), isTrue);
    expect(documented('put', 'notificationPreferences'), isTrue, reason: 'routes ignore case');
    expect(
      documented('get', 'notificationpreferences?page=2'),
      isTrue,
      reason: 'the query is not part of the path',
    );
  });

  test('flags a renamed path, a wrong method or an extra segment', () {
    expect(documented('get', 'event/1'), isFalse);
    expect(documented('post', r'events/$id'), isFalse);
    expect(documented('get', r'events/$id/extra'), isFalse);
    expect(documented('get', 'auth/login'), isFalse);
  });
}
