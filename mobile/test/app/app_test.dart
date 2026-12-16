import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_member_api.dart';
import '../helpers.dart';

void main() {
  Future<InMemorySessionStore> pumpApp(WidgetTester tester, SessionState saved) async {
    // A real phone's screen, as members use it.
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = InMemorySessionStore(saved);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionStoreProvider.overrideWithValue(store), FakeMemberServer().override],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('signed out, the app opens on the welcome screen', (tester) async {
    await pumpApp(tester, const SessionState());

    expect(find.text('Join a community'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
  });

  testWidgets('signed in, the app opens on home for the current account', (tester) async {
    await pumpApp(tester, SessionState(sessions: [session('a')], currentInstitutionId: 'a'));

    expect(find.text('Welcome back, Ama'), findsOneWidget);
    expect(find.text('Institution a'), findsOneWidget);
  });

  testWidgets('the tab bar stays on every page, and one tap on a tab leaves them all', (
    tester,
  ) async {
    await pumpApp(tester, SessionState(sessions: [session('a')], currentInstitutionId: 'a'));
    final bar = find.byType(AppTabBar);

    // More, then Settings, then Notifications: three pages deep.
    await tester.tap(find.descendant(of: bar, matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Settings'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(bar, findsOneWidget);
    // The tab it came from is still the one lit.
    expect(tester.widget<AppTabBar>(bar).selectedIndex, 4);

    await tester.tap(find.descendant(of: bar, matching: find.text('Events')));
    await tester.pumpAndSettle();
    expect(tester.widget<AppTabBar>(bar).selectedIndex, 3);
    expect(find.text('Upcoming'), findsOneWidget); // the Events tab's own first page

    // Back on More, the pages left behind are gone: its first page shows.
    await tester.tap(find.descendant(of: bar, matching: find.text('More')));
    await tester.pumpAndSettle();
    expect(find.text('Your communities'), findsOneWidget);
  });

  testWidgets('Back from a tab goes to Home, and Back from a page goes back one page', (
    tester,
  ) async {
    await pumpApp(tester, SessionState(sessions: [session('a')], currentInstitutionId: 'a'));
    final bar = find.byType(AppTabBar);
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await tester.tap(find.descendant(of: bar, matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Settings'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    await back();
    expect(tester.widget<AppTabBar>(bar).selectedIndex, 4, reason: 'Settings closed onto More');
    await back();
    expect(tester.widget<AppTabBar>(bar).selectedIndex, 0, reason: 'More gave way to Home');
  });

  testWidgets('switching account from More changes what home shows', (tester) async {
    await pumpApp(
      tester,
      SessionState(sessions: [session('a'), session('b')], currentInstitutionId: 'a'),
    );

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Institution b'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Institution b'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back, Ama'), findsOneWidget);
    expect(find.text('Institution b'), findsOneWidget);
  });

  testWidgets('signing out of the only account returns to welcome, offering that institution', (
    tester,
  ) async {
    final store = await pumpApp(
      tester,
      SessionState(sessions: [session('a')], currentInstitutionId: 'a'),
    );

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Sign out of Institution a'),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await tester.ensureVisible(find.text('Sign out of Institution a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out of Institution a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(find.text('Join a community'), findsOneWidget);
    expect(find.text('Institution a'), findsOneWidget);
    expect(find.text('Use an email code instead'), findsOneWidget);
    expect(store.saved.sessions, isEmpty);
  });
}
