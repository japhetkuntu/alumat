import 'dart:async';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:alumunion_app/features/spotlights/domain/spotlight_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> signedIn(WidgetTester tester, {List<String> disabled = const []}) async {
    tester.view.physicalSize = const Size(1206, 2622); // iPhone 17 Pro at 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer(disabledFeatures: disabled);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          server.override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    return server;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.dragUntilVisible(
        find.text(text),
        find.byType(Scrollable).last,
        const Offset(0, -200),
      );
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<FakeMemberServer> openSpotlights(WidgetTester tester) async {
    final server = await signedIn(tester);
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Spotlights');
    return server;
  }

  void go(WidgetTester tester, String route) {
    unawaited(GoRouter.of(tester.element(find.byType(Scaffold).last)).push(route));
  }

  testWidgets('stories show who they are about, the featured month and a shared birthday', (
    tester,
  ) async {
    await openSpotlights(tester);

    expect(find.text("Planning the pit that feeds Tarkwa's plant"), findsOneWidget);
    expect(find.text('Esther Dogbe'), findsOneWidget);
    expect(find.text('Class of 2016'), findsOneWidget);
    expect(find.text('Featured'), findsOneWidget);
    expect(find.text('Dec 2026'), findsOneWidget);
    expect(find.text('Kwabena Appiah & Dzifa Addo'), findsOneWidget);
    expect(find.text('Birthday'), findsOneWidget);
    // Someone else's story under review is never listed.
    expect(find.text('Running night shifts at Tema'), findsNothing);
  });

  testWidgets('a story opens in full, paragraph by paragraph, and can be reported', (tester) async {
    final server = await openSpotlights(tester);
    await tester.tap(find.text("Planning the pit that feeds Tarkwa's plant"));
    await tester.pumpAndSettle();

    expect(
      find.text('Esther builds the quarterly pit designs at Gold Fields Ghana.'),
      findsOneWidget,
    );
    expect(find.textContaining('She started as a graduate surveyor'), findsOneWidget);
    expect(find.text('Spotlight for Dec 2026'), findsOneWidget);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report story'));
    await tester.pumpAndSettle();
    expect(find.text('Report this story'), findsOneWidget);
    expect(server.reports, isEmpty);
  });

  testWidgets('your stories show where each stands, and your own has no report', (tester) async {
    await openSpotlights(tester);
    await tester.tap(find.text('Yours'));
    await tester.pumpAndSettle();

    expect(find.text('Under review'), findsOneWidget);
    expect(find.text('Not published'), findsOneWidget);

    await tester.tap(find.text('My first site safety audit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Only you can see it for now'), findsOneWidget);
    expect(find.byTooltip('More'), findsNothing);
  });

  testWidgets('sharing a story checks it, sends it and shows it under review', (tester) async {
    final server = await openSpotlights(tester);
    await tester.tap(find.text('Share your story'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send for review'));
    await tester.pumpAndSettle();
    expect(find.text('Give your story a title'), findsOneWidget);
    expect(find.textContaining('20 more characters'), findsOneWidget);
    expect(server.storiesSent, isEmpty);

    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Ten years at Newmont');
    await tester.enterText(
      find.widgetWithText(TextField, 'Your story'),
      'I joined as a trainee metallurgist in 2019.\n\nNow I run the leach circuit.',
    );
    await tester.tap(find.text('Send for review'));
    await tester.pumpAndSettle();

    expect(server.storiesSent.single['title'], 'Ten years at Newmont');
    // Back on the list, on Yours, with the new story first.
    expect(find.text('Ten years at Newmont'), findsOneWidget);
    expect(find.text('Under review'), findsNWidgets(2));
  });

  testWidgets("someone else's story under review reads as gone", (tester) async {
    await signedIn(tester);
    go(tester, Routes.spotlight('s4'));
    await tester.pumpAndSettle();
    expect(find.text('This story is no longer here'), findsOneWidget);
  });

  testWidgets('a spotlight on Home opens the story', (tester) async {
    await signedIn(tester);
    await tapText(tester, "Spotlight: Planning the pit that feeds Tarkwa's plant");
    expect(
      find.text('Esther builds the quarterly pit designs at Gold Fields Ghana.'),
      findsOneWidget,
    );
  });

  testWidgets('a community without spotlights has no row for them', (tester) async {
    await signedIn(tester, disabled: ['Spotlights']);
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    expect(find.text('Spotlights'), findsNothing);
  });

  test('notification links open spotlights in the app', () {
    expect(appRouteFor('/spotlights'), Routes.spotlights);
    expect(appRouteFor('/spotlights/s1'), Routes.spotlight('s1'));
  });

  test('a story splits into paragraphs at blank lines', () {
    final s = Spotlight(
      id: 'x',
      title: 't',
      createdAt: DateTime(2026),
      story: 'First line.\r\n\r\n  Second paragraph,\nstill second.\n\n\n',
    );
    expect(s.paragraphs, ['First line.', 'Second paragraph,\nstill second.']);
  });
}
