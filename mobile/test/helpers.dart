import 'dart:convert';
import 'dart:typed_data';

import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:dio/dio.dart';

/// Keeps sessions in memory, and counts writes so tests can check every change is saved.
class InMemorySessionStore implements SessionStore {
  InMemorySessionStore([this.saved = const SessionState()]);

  SessionState saved;
  int writes = 0;

  @override
  Future<SessionState> read() async => saved;

  @override
  Future<void> write(SessionState state) async {
    saved = state;
    writes++;
  }
}

InstitutionSummary institution(String id, {String? color}) =>
    InstitutionSummary(id: id, slug: 'slug-$id', name: 'Institution $id', primaryColorHex: color);

Session session(String institutionId, {String access = 'access', String refresh = 'refresh'}) =>
    Session(
      institution: institution(institutionId),
      member: SessionMember(
        id: 'member-$institutionId',
        email: 'ama@example.test',
        firstName: 'Ama',
        lastName: 'Mensah',
      ),
      tokens: AuthTokens(accessToken: access, refreshToken: refresh),
    );

/// A canned server for Dio: [handle] answers each request with a status and a JSON body.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handle);

  final (int, Object?) Function(RequestOptions request) handle;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = handle(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The API's envelope.
Map<String, Object?> ok(Object? data) => {'code': 200, 'message': 'OK', 'data': data};
