import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> signedIn(WidgetTester tester, {List<String> disabled = const []}) async {
    tester.view.physicalSize = const Size(1170, 2760); // an iPhone screen at 3x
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

  AppTabBar navBar(WidgetTester tester) => tester.widget(find.byType(AppTabBar));
  List<String> tabLabels(WidgetTester tester) => [for (final d in navBar(tester).items) d.label];

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  /// The directory lives in More.
  Future<void> openDirectory(WidgetTester tester) async {
    await openTab(tester, 'More');
    await tester.ensureVisible(find.text('Directory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Directory'));
    await tester.pumpAndSettle();
  }

  testWidgets('home shows the membership card, dues, events and news', (tester) async {
    await signedIn(tester);

    expect(find.text('Welcome back, Ama'), findsOneWidget);
    expect(find.text('M-0042'), findsOneWidget);
    expect(find.text('Active member'), findsOneWidget);
    expect(find.text('2026 Annual Dues'), findsOneWidget);
    expect(find.text('Homecoming Picnic'), findsOneWidget);

    // The page itself; the row of events scrolls sideways inside it.
    await tester.scrollUntilVisible(
      find.text('New library wing opens'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Kwesi Boateng'), findsOneWidget);
  });

  testWidgets('tabs follow the features the community has switched on', (tester) async {
    await signedIn(tester);
    expect(tabLabels(tester), ['Home', 'Give', 'Connections', 'Events', 'More']);
  });

  testWidgets('a community without events and payments gets neither tab', (tester) async {
    final server = await signedIn(tester, disabled: ['Events', 'Contributions']);

    expect(tabLabels(tester), ['Home', 'Connections', 'More']);
    expect(find.text('Upcoming events'), findsNothing);
    expect(find.text('2026 Annual Dues'), findsNothing);
    expect(server.paths, isNot(contains('GET events')));

    // The indices still reach the right screens.
    await openTab(tester, 'Connections');
    expect(find.text('Esther Dogbe'), findsOneWidget);
    await openDirectory(tester);
    expect(find.text('Search by name, company or role'), findsOneWidget);
  });

  testWidgets('RSVP to an event, see it under Going, then cancel', (tester) async {
    final server = await signedIn(tester);

    await openTab(tester, 'Events');
    await tester.tap(find.text('Homecoming Picnic'));
    await tester.pumpAndSettle();

    expect(find.text('12 people going · 88 spaces left'), findsOneWidget);
    await tester.tap(find.text("I'm going"));
    await tester.pumpAndSettle();

    expect(server.going, {'ev1'});
    expect(find.text("You're going"), findsOneWidget);
    expect(find.text('13 people going · 87 spaces left'), findsOneWidget);

    await tester.tap(find.text('Cancel RSVP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel RSVP').last); // the dialog's button
    await tester.pumpAndSettle();

    expect(server.going, isEmpty);
    expect(find.text("I'm going"), findsOneWidget);
  });

  testWidgets('directory search waits for typing to pause', (tester) async {
    final server = await signedIn(tester);
    await openDirectory(tester);
    expect(find.text('Kwesi Boateng'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zz');
    await tester.pump(const Duration(milliseconds: 100));
    expect(server.adapter.requests.where((r) => r.queryParameters['search'] == 'zz'), isEmpty);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('No one matches "zz"'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kwesi Boateng'));
    await tester.pumpAndSettle();
    expect(find.text('Engineer at Ghana Water'), findsOneWidget);
    expect(find.text("Kwesi hasn't shared contact details in the directory."), findsOneWidget);
  });

  testWidgets("a member's profile can be reported", (tester) async {
    final server = await signedIn(tester);
    await openDirectory(tester);
    await tester.tap(find.text('Kwesi Boateng'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Report or block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report profile'));
    await tester.pumpAndSettle();
    expect(find.textContaining('within 24 hours'), findsOneWidget);

    await tester.tap(find.text('Inappropriate content'));
    final send = find.text('Send report');
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(server.reports.single['entityType'], 'Member');
    expect(server.reports.single['reason'], 'Inappropriate content');
  });

  testWidgets('a member can be blocked from their profile, after being asked', (tester) async {
    final server = await signedIn(tester);
    await openDirectory(tester);
    await tester.tap(find.text('Kwesi Boateng'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Report or block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block member'));
    await tester.pumpAndSettle();
    expect(find.text('Block Kwesi Boateng?'), findsOneWidget);
    expect(server.blocked, isEmpty);

    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(server.blocked, hasLength(1));
  });
}
