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
  Future<FakeMemberServer> openForum(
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
      await tester.ensureVisible(find.text('Forum'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forum'));
      await tester.pumpAndSettle();
    }
    return server;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    // A long form builds its rows lazily: scroll until the one wanted exists.
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        300,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('the forum lists threads and says which still need a reply', (tester) async {
    await openForum(tester);

    expect(find.text('Advice on moving into mine planning'), findsOneWidget);
    expect(find.textContaining('2 replies, latest from Ama Mensah'), findsOneWidget);
    expect(find.text('Who is going to homecoming?'), findsOneWidget);
    expect(find.text('Be the first to reply'), findsOneWidget);
  });

  testWidgets('picking a category or a sort asks the server for just those threads', (
    tester,
  ) async {
    final server = await openForum(tester);

    await tapText(tester, 'All categories');
    expect(find.text('Careers'), findsWidgets);
    await tapText(tester, 'Careers');
    expect(server.threadQueries.last['categoryId'], 'cat1');
    expect(find.text('Who is going to homecoming?'), findsNothing);

    await tapText(tester, 'Needs a reply');
    expect(server.threadQueries.last['filter'], 'unanswered');
    expect(server.threadQueries.last['categoryId'], 'cat1');
  });

  testWidgets('a thread shows the opening post and replies, and the best answer stands out', (
    tester,
  ) async {
    await openForum(tester);
    await tapText(tester, 'Advice on moving into mine planning');

    expect(find.text('Started the thread'), findsOneWidget);
    expect(find.textContaining('Where do I start?'), findsOneWidget);
    expect(find.text('Most helpful'), findsOneWidget);
    // Someone else's reply can be marked; the member's own shows its count instead.
    expect(find.text('Helpful · 3'), findsOneWidget);
    expect(find.text('1 found this helpful'), findsOneWidget);
  });

  testWidgets('marking a reply helpful shows at once and the server keeps it', (tester) async {
    final server = await openForum(tester);
    await tapText(tester, 'Advice on moving into mine planning');

    await tapText(tester, 'Helpful · 3');

    expect(find.text('Marked helpful · 4'), findsOneWidget);
    expect(server.posts['t1']![1]['markedHelpfulByMe'], isTrue);
  });

  testWidgets('a reply is posted, joins the thread and the count goes up', (tester) async {
    final server = await openForum(tester);
    await tapText(tester, 'Who is going to homecoming?');
    expect(find.textContaining('No replies yet'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Reply to Efua'),
      'Count me in, with two guests.',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Post reply'));
    await tester.pumpAndSettle();

    expect(server.posts['t2']!.last['content'], 'Count me in, with two guests.');
    expect(find.text('Count me in, with two guests.'), findsOneWidget);
    expect(find.text('Reply posted.'), findsOneWidget);
    expect(find.textContaining('1 reply'), findsWidgets);
  });

  testWidgets('starting a thread checks the fields, posts it and opens it', (tester) async {
    final server = await openForum(tester);
    await tapText(tester, 'New thread');

    await tapText(tester, 'Post thread');
    expect(find.text('Give it a title of at least 3 characters'), findsOneWidget);
    expect(find.text('Add a few words of detail'), findsOneWidget);

    await tapText(tester, 'Ask for advice');
    await tester.enterText(
      find.widgetWithText(TextField, 'Details'),
      'Which short courses helped you most?',
    );
    await tapText(tester, 'Post thread');

    expect(server.threads.first['title'], 'I would love some advice on');
    // No category chosen: the first by the community's order, as on the web.
    expect(server.threads.first['categoryId'], 'cat2');
    expect(find.text('Thread posted.'), findsOneWidget);
    expect(find.text('Which short courses helped you most?'), findsOneWidget);
  });

  testWidgets('a half-written thread is not thrown away by Back or by a tab', (tester) async {
    await openForum(tester);
    await tapText(tester, 'New thread');
    final details = find.widgetWithText(TextField, 'Details');
    await tester.enterText(details, 'Has anyone moved into consulting?');
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tapText(tester, 'Keep editing');
    expect(find.text('Has anyone moved into consulting?'), findsOneWidget);

    final home = find.descendant(of: find.byType(AppTabBar), matching: find.text('Home'));
    await tester.tap(home);
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tapText(tester, 'Discard');
    expect(find.text('Welcome back, Ama'), findsOneWidget);
  });

  testWidgets('an untouched form closes without asking', (tester) async {
    await openForum(tester);
    await tapText(tester, 'New thread');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsNothing);
    expect(find.text('New thread'), findsOneWidget);
  });

  testWidgets('a thread can be reported with a reason', (tester) async {
    final server = await openForum(tester);
    await tapText(tester, 'Who is going to homecoming?');

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Report thread');
    await tapText(tester, 'Send report');
    expect(find.text('Choose a reason.'), findsOneWidget);

    await tapText(tester, 'Scam or fraud');
    await tapText(tester, 'Send report');

    expect(server.reports.single, {
      'entityType': 'ForumThread',
      'entityId': 't2',
      'entityTitle': 'Who is going to homecoming?',
      'reason': 'Scam or fraud',
    });
    expect(find.textContaining('sent to the administrators'), findsOneWidget);
  });

  testWidgets("a single reply can be reported, and the member's own reply has no menu", (
    tester,
  ) async {
    final server = await openForum(tester);
    await tapText(tester, 'Advice on moving into mine planning');

    expect(find.byTooltip('More about this reply'), findsOneWidget);
    await tester.tap(find.byTooltip('More about this reply'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Report reply');
    expect(find.text('Report this reply'), findsOneWidget);

    await tapText(tester, 'Harassment or abuse');
    await tester.enterText(find.byType(TextField).last, 'Keeps posting this.');
    await tapText(tester, 'Send report');

    expect(server.reports.single, {
      'entityType': 'ForumPost',
      'entityId': 'p2',
      'reason': 'Harassment or abuse',
      'details': 'Keeps posting this.',
    });
    expect(find.textContaining('sent to the administrators'), findsOneWidget);
    expect(find.textContaining('short course'), findsOneWidget);
  });

  testWidgets('blocking someone from their reply asks first, then hides what they wrote', (
    tester,
  ) async {
    final server = await openForum(tester);
    await tapText(tester, 'Advice on moving into mine planning');

    // The member's own reply has no menu: only others can be blocked.
    expect(find.byTooltip('More about this reply'), findsOneWidget);
    await tester.tap(find.byTooltip('More about this reply'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Block Yaw Darko');
    expect(find.text('Block Yaw Darko?'), findsOneWidget);

    await tapText(tester, 'Cancel');
    expect(server.blocked, isEmpty);

    await tester.tap(find.byTooltip('More about this reply'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Block Yaw Darko');
    await tapText(tester, 'Block');

    expect(server.blocked, {'d3'});
    expect(find.textContaining('short course'), findsNothing);
    expect(find.text('Yaw Darko is blocked.'), findsOneWidget);
  });

  testWidgets("blocking a thread's author leaves the thread and it is gone from the list", (
    tester,
  ) async {
    final server = await openForum(tester);
    await tapText(tester, 'Who is going to homecoming?');

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Block Efua Asante');
    await tapText(tester, 'Block');

    expect(server.blocked, {'d2'});
    expect(find.text('Forum'), findsOneWidget);
    expect(find.text('Who is going to homecoming?'), findsNothing);
    expect(find.text('Advice on moving into mine planning'), findsOneWidget);
  });

  testWidgets('the member cannot block themselves from their own thread', (tester) async {
    final server = await openForum(tester);
    await tapText(tester, 'New thread');
    await tapText(tester, 'Ask for advice');
    await tester.enterText(
      find.widgetWithText(TextField, 'Details'),
      'Which short courses helped you most?',
    );
    await tapText(tester, 'Post thread');

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Report thread'), findsOneWidget);
    expect(find.textContaining('Block'), findsNothing);
    expect(server.blocked, isEmpty);
  });

  testWidgets('blocked members are listed in Settings and can be unblocked', (tester) async {
    final server = await openForum(tester);
    server.blocked.add('d3');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapText(tester, 'Settings');
    await tapText(tester, 'Blocked members');

    expect(find.text('Yaw Darko'), findsOneWidget);
    expect(find.text('Class of 2018'), findsOneWidget);
    await tapText(tester, 'Unblock');

    expect(server.blocked, isEmpty);
    expect(find.text("You haven't blocked anyone"), findsOneWidget);
  });

  testWidgets('a community with the forum switched off has no Forum in More', (tester) async {
    await openForum(tester, disabled: ['Forum']);
    expect(find.text('Forum'), findsNothing);
  });

  test('forum notifications open the thread in the app', () {
    expect(appRouteFor('https://umat.example.test/forum/t9'), Routes.forumThread('t9'));
    expect(appRouteFor('/forum'), Routes.forum);
  });
}
