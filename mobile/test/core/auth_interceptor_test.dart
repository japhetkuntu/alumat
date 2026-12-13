import 'package:alumunion_app/core/api/auth_interceptor.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  late AuthTokens? tokens;
  late List<AuthTokens?> changes;

  Dio client(FakeAdapter server) {
    final options = BaseOptions(baseUrl: 'https://demo.example.test/api/v1/');
    final retry = Dio(options)..httpClientAdapter = server;
    return Dio(options)
      ..httpClientAdapter = server
      ..interceptors.add(
        AuthInterceptor(
          readTokens: () => tokens,
          onTokensChanged: (t) async {
            changes.add(t);
            tokens = t;
          },
          retryClient: retry,
        ),
      );
  }

  setUp(() {
    tokens = const AuthTokens(accessToken: 'old', refreshToken: 'r1');
    changes = [];
  });

  test('adds the access token to requests', () async {
    final server = FakeAdapter((_) => (200, ok({})));
    await client(server).get<dynamic>('members/me');
    expect(server.requests.single.headers['Authorization'], 'Bearer old');
  });

  test('on a 401, refreshes once, saves the new tokens and retries', () async {
    final server = FakeAdapter((r) {
      if (r.path == 'auth/refreshtoken') {
        return (200, ok({'accessToken': 'new', 'refreshToken': 'r2'}));
      }
      return r.headers['Authorization'] == 'Bearer new' ? (200, ok('done')) : (401, ok(null));
    });

    final response = await client(server).get<dynamic>('members/me');

    expect((response.data as Map)['data'], 'done');
    expect(changes, [const AuthTokens(accessToken: 'new', refreshToken: 'r2')]);
    expect(server.requests.map((r) => r.path), ['members/me', 'auth/refreshtoken', 'members/me']);
  });

  test('a refused refresh ends the session', () async {
    final server = FakeAdapter((_) => (401, ok(null)));

    await expectLater(client(server).get<dynamic>('members/me'), throwsA(isA<DioException>()));

    expect(changes, [null]);
  });

  test('a server fault during refresh keeps the member signed in', () async {
    final server = FakeAdapter((r) => r.path == 'auth/refreshtoken' ? (503, null) : (401, null));

    await expectLater(client(server).get<dynamic>('members/me'), throwsA(isA<DioException>()));

    expect(changes, isEmpty);
    expect(tokens?.accessToken, 'old');
  });

  test('other errors pass through untouched', () async {
    final server = FakeAdapter((_) => (404, ok(null)));

    await expectLater(client(server).get<dynamic>('members/me'), throwsA(isA<DioException>()));

    expect(server.requests, hasLength(1));
    expect(changes, isEmpty);
  });
}
