import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  late InMemorySessionStore store;

  Future<FakeMemberServer> openApp(
    WidgetTester tester, {
    void Function(FakeMemberServer)? setUp,
  }) async {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer();
    setUp?.call(server);
    store = InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionStoreProvider.overrideWithValue(store), server.override],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    return server;
  }

  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
  }

  testWidgets('the bell counts unread notifications, and opening one marks it and follows it', (
    tester,
  ) async {
    final server = await openApp(tester);
    expect(find.byTooltip('Notifications, 1 unread'), findsOneWidget);

    await tester.tap(find.byTooltip('Notifications, 1 unread'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to the community'), findsOneWidget);

    await tester.tap(find.text('Homecoming Picnic is in 10 days'));
    await tester.pumpAndSettle();

    expect(server.paths, contains('PUT notifications/nt1/read'));
    expect(find.text('Campus Park'), findsWidgets); // the event's own screen
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('a notification that leads to a tab switches to that tab', (tester) async {
    await openApp(
      tester,
      setUp: (server) =>
          server.notifications.first['actionUrl'] = 'https://slug-a.example.test/events',
    );

    await tester.tap(find.byTooltip('Notifications, 1 unread'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Homecoming Picnic is in 10 days'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Mark all read'), findsNothing); // the notifications screen is gone
    final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
    expect(bar.selectedIndex, 3); // Events
  });

  testWidgets('an announcement opens as the full message, inside the app', (tester) async {
    final server = await openApp(
      tester,
      setUp: (server) => server.notifications.first
        ..['title'] = 'Founders Day is moving'
        ..['body'] = "Saturday's service will be in the Great Hall at 10am."
        ..['actionUrl'] = 'https://slug-a.example.test/notifications',
    );

    await tester.tap(find.byTooltip('Notifications, 1 unread'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Founders Day is moving'));
    await tester.pumpAndSettle();

    expect(server.paths, contains('PUT notifications/nt1/read'));
    expect(
      find.widgetWithText(SelectableText, "Saturday's service will be in the Great Hall at 10am."),
      findsOneWidget,
    );
  });

  testWidgets('turning a notification switch off saves it', (tester) async {
    final server = await openApp(tester);
    await openMore(tester);
    await tester.scrollUntilVisible(
      find.text('Settings'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the navigation bar, which sits over the end of the list.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();

    // "Events" is also a tab, so name the switch.
    await tester.tap(find.widgetWithText(SwitchListTile, 'Events'));
    await tester.pumpAndSettle();
    expect(server.preferences['eventReminders'], false);

    await tester.scrollUntilVisible(find.text('Monthly'), 200);
    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(server.preferences['digestFrequency'], 'Monthly');
  });

  testWidgets('deleting the account needs DELETE typed, then signs out of that community', (
    tester,
  ) async {
    final server = await openApp(tester);
    await openMore(tester);
    await tester.scrollUntilVisible(
      find.text('Settings'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the navigation bar, which sits over the end of the list.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();

    final button = find.widgetWithText(FilledButton, 'Delete my account');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(server.deletedWith, 'DELETE');
    expect(store.saved.sessions, isEmpty);
    expect(store.saved.lastInstitution, isNull); // not offered for signing back in
  });

  testWidgets('editing the profile sends only what changed', (tester) async {
    final server = await openApp(tester);
    await openMore(tester);
    await tester.tap(find.text('View and edit your profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Change photo'), findsOneWidget); // the screen lays out
    await tester.enterText(find.widgetWithText(TextField, 'Job title'), 'Mine Planning Engineer');
    await tester.scrollUntilVisible(
      find.text('Save'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(server.profileSaved, {'JobTitle': 'Mine Planning Engineer'});
    expect(find.text('Profile saved'), findsOneWidget);
  });

  testWidgets('a member with paid dues gets a certificate for that year', (tester) async {
    await openApp(tester, setUp: (s) => s.duesPaid = true);
    await openMore(tester);
    await tester.ensureVisible(find.text('Membership certificate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Membership certificate'));
    await tester.pumpAndSettle();

    expect(find.text('Certificate of Membership'), findsOneWidget);
    expect(find.text('2026 MEMBERSHIP YEAR'), findsOneWidget);
    expect(find.text('Ama Mensah'), findsOneWidget);
    expect(find.text('Share or save'), findsOneWidget);
  });

  testWidgets('without paid dues there is no certificate yet', (tester) async {
    await openApp(tester);
    await openMore(tester);
    await tester.ensureVisible(find.text('Membership certificate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Membership certificate'));
    await tester.pumpAndSettle();

    expect(find.text('No certificate yet'), findsOneWidget);
  });

  test('notification links lead to the matching screen, or to the web', () {
    expect(appRouteFor('https://x.example/events/ev1'), Routes.event('ev1'));
    expect(appRouteFor('/events/ev1#updates'), Routes.event('ev1'));
    expect(appRouteFor('/contributions'), Routes.give);
    expect(appRouteFor('/campaigns/c9'), Routes.campaign('c9'));
    expect(appRouteFor('https://x.example/dashboard'), Routes.home);
    expect(appRouteFor('/albums/a1'), Routes.album('a1'));
    expect(appRouteFor('/payouts/p1'), isNull);
    expect(webPathFor('/payouts/p1'), 'payouts/p1');
    expect(webPathFor('/activation?tab=tasks'), 'activation?tab=tasks');
    expect(appRouteFor(null), isNull);
    expect(webPathFor(''), isNull);
  });
}
