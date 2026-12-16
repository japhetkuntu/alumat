import 'dart:async';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_member_api.dart';
import '../helpers.dart';

void main() {
  final tagline = find.text('Stay close to your people');
  final signedIn = SessionState(sessions: [session('a')], currentInstitutionId: 'a');

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('the splash shows as the app opens, then lifts', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          FakeMemberServer().override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tagline, findsOneWidget);

    await tester.pumpAndSettle();
    expect(tagline, findsNothing);
    expect(find.text('Join a community'), findsOneWidget);
  });

  testWidgets('the other tabs have loaded before anyone opens them', (tester) async {
    phone(tester);
    final server = FakeMemberServer();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(InMemorySessionStore(signedIn)),
          server.override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Still on Home: these belong to Give and Connections.
    expect(find.text('Welcome back, Ama'), findsOneWidget);
    expect(server.paths, contains(matches('^GET .*contributions')));
    expect(server.paths, contains(matches('^GET .*campaigns')));
    expect(server.paths, contains(matches('^GET .*introductions')));
  });

  testWidgets('a network that never answers cannot hold the splash up', (tester) async {
    phone(tester);
    final never = Completer<CommunitySettings>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(InMemorySessionStore(signedIn)),
          FakeMemberServer().override,
          communitySettingsProvider.overrideWith((ref) => never.future),
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));
    expect(tagline, findsOneWidget, reason: 'still waiting for the community');

    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tagline, findsNothing);
  });
}
