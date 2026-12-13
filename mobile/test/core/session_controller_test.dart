import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  late InMemorySessionStore store;
  late ProviderContainer container;

  Future<SessionController> controller([SessionState initial = const SessionState()]) async {
    store = InMemorySessionStore(initial);
    container = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.future);
    final notifier = container.read(sessionControllerProvider.notifier);
    return notifier;
  }

  SessionState now() => container.read(sessionControllerProvider).requireValue;

  test('starts from what storage holds', () async {
    await controller(SessionState(sessions: [session('a')], currentInstitutionId: 'a'));
    expect(now().current?.institution.id, 'a');
  });

  test('signing in shows that account, keeps the others, and saves', () async {
    final sessions = await controller();
    await sessions.signedIn(session('a'));
    await sessions.signedIn(session('b'));

    expect(now().current?.institution.id, 'b');
    expect(now().others.map((s) => s.institution.id), ['a']);
    expect(now().lastInstitution?.id, 'b');
    expect(store.saved, now());
  });

  test('signing in again to the same institution replaces its session', () async {
    final sessions = await controller();
    await sessions.signedIn(session('a', access: 'old'));
    await sessions.signedIn(session('a', access: 'new'));

    expect(now().sessions, hasLength(1));
    expect(now().current?.tokens.accessToken, 'new');
  });

  test('switching shows another saved account; an unknown one is ignored', () async {
    final sessions = await controller();
    await sessions.signedIn(session('a'));
    await sessions.signedIn(session('b'));

    await sessions.switchTo('a');
    expect(now().current?.institution.id, 'a');

    await sessions.switchTo('nope');
    expect(now().current?.institution.id, 'a');
  });

  test('signing out falls back to another account and remembers the last institution', () async {
    final sessions = await controller();
    await sessions.signedIn(session('a'));
    await sessions.signedIn(session('b'));

    await sessions.signOutCurrent();
    expect(now().current?.institution.id, 'a');

    await sessions.signOutCurrent();
    expect(now().isSignedIn, isFalse);
    expect(now().lastInstitution?.id, 'a', reason: 'the institution just left');
  });

  test('signing out remembers the institution left, even from an older saved state', () async {
    final sessions = await controller(
      SessionState(sessions: [session('a')], currentInstitutionId: 'a'),
    );
    await sessions.signOutCurrent();
    expect(now().lastInstitution?.id, 'a');
  });

  test('refreshed tokens are saved to that account only', () async {
    final sessions = await controller();
    await sessions.signedIn(session('a'));
    await sessions.signedIn(session('b'));

    await sessions.tokensChanged(
      'a',
      const AuthTokens(accessToken: 'fresh', refreshToken: 'fresh-r'),
    );

    final a = now().sessions.firstWhere((s) => s.institution.id == 'a');
    final b = now().sessions.firstWhere((s) => s.institution.id == 'b');
    expect(a.tokens.accessToken, 'fresh');
    expect(b.tokens.accessToken, 'access');
  });

  test('a session the server ended is removed', () async {
    final sessions = await controller();
    await sessions.signedIn(session('a'));
    await sessions.signedIn(session('b'));

    await sessions.tokensChanged('b', null);

    expect(now().sessions.map((s) => s.institution.id), ['a']);
    expect(now().current?.institution.id, 'a');
  });
}
