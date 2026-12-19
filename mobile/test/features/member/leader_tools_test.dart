import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/features/communities/data/leader_repository.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> openLedGroup(
    WidgetTester tester, {
    List<String> privileges = const ['MessageGroup', 'ManageEvents', 'PostNews'],
    int leftToday = 3,
  }) async {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer()
      ..messagesLeftToday = leftToday
      ..ledGroups = [
        {'scopeType': 'Community', 'scopeId': 'g1', 'privileges': privileges},
      ];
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
    await tester.ensureVisible(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kumasi Chapter'));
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

  test('what a leader types becomes safe paragraphs', () {
    expect(
      LeaderRepository.paragraphs('We meet <Friday>.\nAt six.\n\nBring a friend.'),
      '<p>We meet &lt;Friday&gt;.<br>At six.</p><p>Bring a friend.</p>',
    );
  });

  testWidgets('a leader sees only what their role allows', (tester) async {
    await openLedGroup(tester, privileges: ['PostNews']);

    await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Post news'), findsOneWidget);
    expect(find.text('Invite people'), findsOneWidget);
    expect(find.text('Message everyone'), findsNothing);
    expect(find.text('Create an event'), findsNothing);
  });

  testWidgets('a leader messages the group, told how many will get it', (tester) async {
    final server = await openLedGroup(tester);
    await tapText(tester, 'Message everyone');

    expect(find.textContaining('13 people in Kumasi Chapter get this'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Meeting moved to Saturday.');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    final (path, body) = server.leaderSent.single;
    expect(path, 'manage/groups/Community/g1/message');
    expect(body, {'text': 'Meeting moved to Saturday.'});
    expect(find.text('Message sent'), findsOneWidget);
  });

  testWidgets("with today's messages used up, Send is off", (tester) async {
    await openLedGroup(tester, leftToday: 0);
    await tapText(tester, 'Message everyone');

    expect(find.textContaining('Try again tomorrow'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  testWidgets('leaving a half-written message asks first', (tester) async {
    await openLedGroup(tester);
    await tapText(tester, 'Message everyone');

    await tester.enterText(find.byType(TextField), 'Half a thought');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(ConfirmCard), findsOneWidget);
  });

  testWidgets('a leader posts news for the group', (tester) async {
    final server = await openLedGroup(tester);
    await tapText(tester, 'Post news');

    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    expect(find.text('Give the post a title.'), findsOneWidget);
    expect(server.leaderSent, isEmpty);

    await tester.enterText(find.byType(TextField).first, 'New borehole');
    await tester.enterText(find.byType(TextField).last, 'It opened on Friday.');
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();

    final (path, body) = server.leaderSent.single;
    expect(path, 'manage/groups/Community/g1/news');
    expect(body, {'Title': 'New borehole', 'Content': '<p>It opened on Friday.</p>'});
  });

  testWidgets('an event needs a name, a date and a time before it is sent', (tester) async {
    final server = await openLedGroup(tester);
    await tapText(tester, 'Create an event');

    await tapText(tester, 'Create event');
    expect(find.text('Give the event a name.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'End of year get-together');
    await tapText(tester, 'Create event');
    expect(find.text('Choose the date and the time.'), findsOneWidget);
    expect(server.leaderSent, isEmpty);
  });
}
