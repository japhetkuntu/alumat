import 'dart:async';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> openGroups(
    WidgetTester tester, {
    List<String> disabled = const [],
  }) async {
    tester.view.physicalSize = const Size(1170, 2760);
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
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    if (disabled.isEmpty) {
      await tester.ensureVisible(find.text('Groups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
    }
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

  testWidgets('the list puts your groups first and filters by kind', (tester) async {
    await openGroups(tester);

    expect(find.text('Your groups'), findsOneWidget);
    expect(find.text('More groups to join'), findsOneWidget);
    expect(find.text('You lead this'), findsOneWidget);
    expect(find.textContaining('Old students living in and around Kumasi.'), findsOneWidget);
    expect(find.text('14 members'), findsOneWidget);

    await tapText(tester, 'Team');
    expect(find.text('Football Team'), findsOneWidget);
    expect(find.text('Women in Mining'), findsNothing);
    expect(find.text('Kumasi Chapter'), findsNothing);
  });

  testWidgets('joining says whether you are in or waiting', (tester) async {
    final server = await openGroups(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Join').first);
    await tester.pumpAndSettle();
    expect(find.text('Request sent. A group leader will review it.'), findsOneWidget);
    expect(find.text('Request sent'), findsOneWidget);
    expect(server.groups[1]['myStatus'], 'Pending');

    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Join'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Join'));
    await tester.pumpAndSettle();
    expect(find.text("You're in."), findsOneWidget);
    expect(server.groups[2]['myStatus'], 'Approved');
  });

  testWidgets('a group you are not in shows only how to join', (tester) async {
    final server = await openGroups(tester);
    await tester.tap(find.text('Women in Mining'));
    await tester.pumpAndSettle();

    expect(find.text('Join group'), findsOneWidget);
    expect(find.text('Upcoming events'), findsNothing);
    expect(find.text('Members'), findsNothing);

    await tester.tap(find.text('Join group'));
    await tester.pumpAndSettle();
    expect(find.text('Your request is waiting'), findsOneWidget);

    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();
    expect(find.text('Request cancelled.'), findsOneWidget);
    expect(find.text('Join group'), findsOneWidget);
    expect(server.groups[1].containsKey('myStatus'), isFalse);
  });

  testWidgets('a leader sees requests, events, discussion and members', (tester) async {
    final server = await openGroups(tester);
    await tester.tap(find.text('Kumasi Chapter'));
    await tester.pumpAndSettle();

    expect(find.text('Asking to join'), findsOneWidget);
    expect(find.text('Efua Asante'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Homecoming Picnic'),
      find.byType(Scrollable).last,
      const Offset(0, -200),
    );
    expect(find.text('Homecoming Picnic'), findsOneWidget);
    expect(server.threadQueries.last['communityId'], 'g1');

    await tester.drag(find.byType(Scrollable).last, const Offset(0, 800));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Efua Asante is in.'), findsOneWidget);
    expect(find.text('Asking to join'), findsNothing);
    expect(find.text('3 members'), findsWidgets);

    // Leaders can remove members, but not themselves or other leaders.
    await tester.dragUntilVisible(
      find.text('Kwesi Boateng'),
      find.byType(Scrollable).last,
      const Offset(0, -200),
    );
    expect(find.byTooltip('More about Kwesi Boateng'), findsOneWidget);
    expect(find.byTooltip('More about Ama Mensah'), findsNothing);
    await tester.ensureVisible(find.byTooltip('More about Kwesi Boateng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More about Kwesi Boateng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from group'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Kwesi Boateng was removed.'), findsOneWidget);
    expect(server.groupMembers['g1']!.map((m) => m['memberId']), ['member-a', 'd2']);
  });

  testWidgets("a group's page shows the group's news", (tester) async {
    await openGroups(tester);
    await tester.tap(find.text('Kumasi Chapter'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Chapter meets at Adum on Friday'),
      find.byType(Scrollable).last,
      const Offset(0, -200),
    );
    expect(find.text('News'), findsOneWidget);
    expect(find.text('New library wing opens'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('a discussion started in a group belongs to it', (tester) async {
    final server = await openGroups(tester);
    await tester.tap(find.text('Kumasi Chapter'));
    await tester.pumpAndSettle();

    await tapText(tester, 'Start one');
    expect(find.text('Start a discussion'), findsOneWidget);
    expect(find.text('Only members of this group see it.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Meet-up in March');
    await tester.enterText(
      find.widgetWithText(TextField, 'Details'),
      'Who is around in March for a meet-up?',
    );
    await tapText(tester, 'Post thread');

    expect(server.threads.first['communityId'], 'g1');
  });

  testWidgets('a member can leave; leaders are not offered it', (tester) async {
    final server = await openGroups(tester);
    expect(find.byTooltip('More'), findsNothing);

    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Join').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Join').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Football Team'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Members'),
      200,
      scrollable: find.byType(Scrollable).last,
    );

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave group'));
    await tester.pumpAndSettle();
    expect(find.text('Leave this group?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave group'));
    await tester.pumpAndSettle();
    expect(find.text('You left the group.'), findsOneWidget);
    expect(find.text('Join group'), findsOneWidget);
    expect(server.groups[2].containsKey('myStatus'), isFalse);
  });

  testWidgets('a group that is gone says so', (tester) async {
    await openGroups(tester);
    unawaited(GoRouter.of(tester.element(find.text('Your groups'))).push(Routes.community('nope')));
    await tester.pumpAndSettle();
    expect(find.text('This group is no longer here'), findsOneWidget);
  });

  testWidgets('groups switched off hide the row', (tester) async {
    await openGroups(tester, disabled: ['Communities']);
    expect(find.text('Groups'), findsNothing);
    expect(find.text('Forum'), findsOneWidget);
  });

  test('group notifications open the group in the app', () {
    expect(appRouteFor('https://slug-a.example.test/communities/g1'), Routes.community('g1'));
    expect(appRouteFor('/communities'), Routes.communities);
  });
}
