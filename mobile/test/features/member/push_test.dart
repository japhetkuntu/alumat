import 'dart:async';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/core/push/push_messaging.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

class FakePush implements PushMessaging {
  String? value = 'phone-token';
  int forgotten = 0;
  final tapped = StreamController<Map<String, Object?>>();

  @override
  Future<String?> token() async => value;

  @override
  Future<String?> existingToken() async => value;

  @override
  Future<void> forget() async => forgotten++;

  @override
  Stream<String> get tokenChanges => const Stream.empty();

  @override
  Stream<Map<String, Object?>> get taps => tapped.stream;

  @override
  Stream<void> get arrivals => const Stream.empty();
}

void main() {
  late FakePush push;
  late FakeMemberServer server;
  late FakeAdapter signOutServer;
  late List<String> registered;
  late InMemorySessionStore store;

  Future<void> openApp(WidgetTester tester, {List<Session>? sessions}) async {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    push = FakePush();
    server = FakeMemberServer();
    signOutServer = FakeAdapter((_) => (200, ok(null)));
    registered = [];
    store = InMemorySessionStore(
      SessionState(sessions: sessions ?? [session('a')], currentInstitutionId: 'a'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          server.override,
          pushMessagingProvider.overrideWithValue(push),
          accountApiProvider.overrideWith(
            (ref, institution) => MemberApi(
              Dio(BaseOptions(baseUrl: 'https://${institution.slug}.example.test/api/v1/'))
                ..httpClientAdapter = FakeAdapter((r) {
                  registered.add('${institution.id} ${r.method} ${r.path}');
                  return (200, ok(null));
                }),
            ),
          ),
          institutionPublicClientProvider.overrideWith(
            (ref, slug) =>
                Dio(BaseOptions(baseUrl: 'https://$slug.example.test/api/v1/'))
                  ..httpClientAdapter = signOutServer,
          ),
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a signed-in phone registers itself for push', (tester) async {
    await openApp(tester);
    expect(registered, ['a POST devicetokens']);
  });

  testWidgets('it registers for every community with the same email, the open one last', (
    tester,
  ) async {
    final other = session('c');
    await openApp(
      tester,
      sessions: [
        session('a'),
        session('b'),
        other.copyWith(member: other.member.copyWith(email: 'kofi@example.test')),
      ],
    );
    expect(registered, ['b POST devicetokens', 'a POST devicetokens']);
  });

  testWidgets('signing out of one community keeps push on for the others', (tester) async {
    await openApp(tester, sessions: [session('a'), session('b')]);
    registered.clear();
    final container = ProviderScope.containerOf(tester.element(find.byType(AlumUnionApp)));
    final signingOut = container.read(sessionControllerProvider.notifier).signOutCurrent();
    await tester.pumpAndSettle();
    await signingOut;

    expect(signOutServer.requests.single.method, 'DELETE');
    expect(push.forgotten, 0);
    expect(registered, ['b POST devicetokens']);
  });

  testWidgets('tapping a notification opens what it is about', (tester) async {
    await openApp(tester);
    push.tapped.add({
      'institutionId': 'a',
      'memberId': 'member-a',
      'actionUrl': 'https://slug-a.example.test/events/ev1',
    });
    await tester.pumpAndSettle();
    expect(find.text('Campus Park'), findsWidgets);
  });

  testWidgets('a notification from another of their communities switches to it first', (
    tester,
  ) async {
    await openApp(tester, sessions: [session('a'), session('b')]);
    push.tapped.add({
      'institutionId': 'b',
      'memberId': 'member-b',
      'actionUrl': 'https://slug-b.example.test/events/ev1',
    });
    await tester.pumpAndSettle();
    expect(store.saved.currentInstitutionId, 'b');
    expect(find.text('Campus Park'), findsWidgets);
  });

  testWidgets('a notification for an account no longer on the phone does nothing', (tester) async {
    await openApp(tester);
    push.tapped.add({
      'institutionId': 'a',
      'memberId': 'someone-else',
      'actionUrl': 'https://slug-a.example.test/events/ev1',
    });
    await tester.pumpAndSettle();
    expect(find.text('Campus Park'), findsNothing);
  });

  testWidgets('signing out takes the phone off the push list first', (tester) async {
    await openApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(AlumUnionApp)));
    final signingOut = container.read(sessionControllerProvider.notifier).signOutCurrent();
    await tester.pumpAndSettle();
    await signingOut;

    final request = signOutServer.requests.single;
    expect('${request.method} ${request.path}', 'DELETE devicetokens');
    expect(request.data, {'token': 'phone-token'});
    expect(request.headers['Authorization'], 'Bearer access');
    expect(push.forgotten, 1);
    expect(store.saved.sessions, isEmpty);
  });
}
