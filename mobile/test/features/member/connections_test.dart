import 'dart:async';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/features/introductions/data/introductions_repository.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/conversation_screen.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> signedIn(WidgetTester tester, {List<String> disabled = const []}) async {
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
    return server;
  }

  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
  }

  Finder tab(String label) =>
      find.descendant(of: find.byType(AppTabBar), matching: find.text(label));

  Future<void> openConnections(WidgetTester tester) async {
    await tester.tap(tab('Connections'));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Connections is the middle tab and counts what is waiting', (tester) async {
    await signedIn(tester);
    final labels = [
      for (final d in tester.widget<AppTabBar>(find.byType(AppTabBar)).items) d.label,
    ];
    expect(labels, ['Home', 'Give', 'Connections', 'Events', 'More']);
    // One unread chat and one request.
    expect(find.descendant(of: find.byType(AppTabBar), matching: find.text('2')), findsOneWidget);
  });

  testWidgets('Connections is hidden when the community turned introductions off', (tester) async {
    await signedIn(tester, disabled: ['Introductions']);
    expect(tab('Connections'), findsNothing);
    await openMore(tester);
    expect(find.text('Connections'), findsNothing);
  });

  testWidgets('chats list the latest message, and ended ones fold away', (tester) async {
    await signedIn(tester);
    await openConnections(tester);
    expect(find.text('Esther Dogbe'), findsOneWidget);
    expect(find.textContaining('Thursday at 7pm works'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Unread'),
      findsOneWidget,
    );

    expect(find.text('Yaw Darko'), findsNothing);
    await tapText(tester, 'Ended and blocked · 1');
    expect(find.text('Yaw Darko'), findsOneWidget);
    expect(find.text('You ended this. Tap to resume.'), findsOneWidget);
  });

  testWidgets('a chat shows the messages, and a sent one appears at once', (tester) async {
    final server = await signedIn(tester);
    await openConnections(tester);
    await tapText(tester, 'Esther Dogbe');

    expect(find.text('Mine Planning Engineer at Gold Fields Ghana'), findsOneWidget);
    expect(find.textContaining('shift supervisor in the pit'), findsOneWidget);
    expect(find.textContaining('Your note'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Thursday is perfect. Thank you, Esther!');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();

    expect(find.text('Thursday is perfect. Thank you, Esther!'), findsOneWidget);
    final messages = (server.intros.first['messages']! as List).cast<Map<String, Object?>>();
    expect(messages.last['body'], 'Thursday is perfect. Thank you, Esther!');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  group('a message that does not send', () {
    Future<_Flaky> failToSend(WidgetTester tester) async {
      final repo = _Flaky();
      tester.view.physicalSize = const Size(1206, 2622);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [introductionsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const ConversationScreen(id: 'c'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'See you on Thursday');
      await tester.pump();
      await tester.tap(find.byTooltip('Send message'));
      await tester.pump();
      // The member is already writing the next one when the first fails.
      await tester.enterText(find.byType(TextField), 'Also');
      repo.fail();
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('stays in the chat, and the next one being typed is untouched', (tester) async {
      await failToSend(tester);

      expect(find.text('See you on Thursday'), findsOneWidget);
      expect(find.text('Not sent'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Also');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('can be tried again', (tester) async {
      final repo = await failToSend(tester);

      await tester.tap(find.text('Try again'));
      await tester.pump();
      repo.succeed();
      await tester.pumpAndSettle();

      expect(repo.sent, ['See you on Thursday', 'See you on Thursday']);
      expect(find.text('See you on Thursday'), findsOneWidget);
      expect(find.text('Not sent'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('can be deleted', (tester) async {
      await failToSend(tester);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('See you on Thursday'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('only a few emoji on their own are shown large', () {
    expect(['🎉', '🙏🏾', '😂😂😂'].every(isJustEmoji), isTrue);
    expect(['ok 🎉', 'hello', '2', '😂😂😂😂', ''].any(isJustEmoji), isFalse);
  });

  testWidgets('accepting a request opens the chat with a way to say hello', (tester) async {
    final server = await signedIn(tester);
    await openConnections(tester);
    await tapText(tester, 'Requests');
    expect(find.text('Waiting for you'), findsOneWidget);
    expect(find.textContaining('haul-truck maintenance'), findsOneWidget);

    await tapText(tester, 'Efua Asante');
    expect(find.text('Efua Asante would like to be introduced to you'), findsOneWidget);
    await tapText(tester, 'Accept');

    expect(server.intros[1]['status'], 'Accepted');
    expect(find.text("You're connected with Efua Asante"), findsOneWidget);
    expect(find.text('Say hello to start the conversation'), findsOneWidget);
    await tapText(tester, 'Hi Efua, thanks for connecting!');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Hi Efua, thanks for connecting!',
    );
  });

  testWidgets('declining a request goes back and tells the member they are not told', (
    tester,
  ) async {
    final server = await signedIn(tester);
    await openConnections(tester);
    await tapText(tester, 'Requests');
    await tapText(tester, 'Efua Asante');
    await tapText(tester, 'Decline');

    // It can't be undone, so a stray tap changes nothing.
    expect(find.text('Decline this request?'), findsOneWidget);
    await tapText(tester, 'Cancel');
    expect(server.intros[1]['status'], 'Pending');
    await tapText(tester, 'Decline');
    await tapText(tester, 'Decline'); // the dialog's button

    expect(server.intros[1]['status'], 'Declined');
    expect(find.text("Declined. They won't be told."), findsOneWidget);
    expect(find.text('Nobody is waiting on you.'), findsOneWidget);
  });

  testWidgets('a request can be accepted from the list, landing in the chat', (tester) async {
    final server = await signedIn(tester);
    await openConnections(tester);
    await tapText(tester, 'Requests');
    await tapText(tester, 'Accept');
    await tester.pump(const Duration(seconds: 3)); // the little celebration clears itself
    await tester.pumpAndSettle();

    expect(server.intros[1]['status'], 'Accepted');
    expect(find.text('Say hello to start the conversation'), findsOneWidget);
  });

  testWidgets('declining from the list asks first', (tester) async {
    final server = await signedIn(tester);
    await openConnections(tester);
    await tapText(tester, 'Requests');
    await tapText(tester, 'Decline');
    expect(find.text('Decline this request?'), findsOneWidget);
    await tapText(tester, 'Cancel');
    expect(server.intros[1]['status'], 'Pending');

    await tapText(tester, 'Decline');
    await tapText(tester, 'Decline'); // the dialog's button
    expect(server.intros[1]['status'], 'Declined');
    expect(find.text('Nobody is waiting on you.'), findsOneWidget);
  });

  testWidgets('ending a chat asks first, then offers to resume', (tester) async {
    final server = await signedIn(tester);
    await openConnections(tester);
    await tapText(tester, 'Esther Dogbe');
    await tester.tap(find.byTooltip('Options for your conversation with Esther'));
    await tester.pumpAndSettle();
    await tapText(tester, 'End conversation');
    expect(find.text('End this conversation?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'End conversation'));
    await tester.pumpAndSettle();

    expect(server.intros.first['status'], 'Ended');
    expect(find.text('You ended this conversation'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    // Let the "Conversation ended." note clear; it sits over the button.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tapText(tester, 'Resume');
    expect(server.intros.first['status'], 'Accepted');
    expect(find.byTooltip('Send message'), findsOneWidget);
  });

  testWidgets('a conversation can be reported to the administrators', (tester) async {
    final server = await signedIn(tester);
    await openConnections(tester);
    await tapText(tester, 'Esther Dogbe');
    await tester.tap(find.byTooltip('Options for your conversation with Esther'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Report');
    expect(find.text('Report this conversation'), findsOneWidget);
    await tapText(tester, 'Harassment or abuse');
    await tapText(tester, 'Send report');

    expect(server.reports.single['entityId'], 'i1');
    expect(server.reports.single['reason'], 'Harassment or abuse');
    expect(
      find.text('Thank you. Your report has been sent to the administrators.'),
      findsOneWidget,
    );
  });

  testWidgets('a member profile asks for an introduction with a note', (tester) async {
    final server = await signedIn(tester);
    await openMore(tester);
    await tapText(tester, 'Directory');
    await tapText(tester, 'Kwesi Boateng');
    await tapText(tester, 'Ask Kwesi for an introduction');

    final send = find.widgetWithText(FilledButton, 'Send request');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tapText(tester, "We're from the same programme and I'd love to connect.");
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(find.text('Request sent'), findsOneWidget);
    expect(server.intros.last['reason'], "We're from the same programme and I'd love to connect.");
    await tapText(tester, 'Done');
    expect(find.textContaining('Request sent just now'), findsOneWidget);
    expect(find.text('Withdraw request'), findsOneWidget);
  });

  testWidgets('a request sent by mistake can be undone at once, with the note still there', (
    tester,
  ) async {
    final server = await signedIn(tester);
    await openMore(tester);
    await tapText(tester, 'Directory');
    await tapText(tester, 'Kwesi Boateng');
    await tapText(tester, 'Ask Kwesi for an introduction');
    const note = "We're from the same programme and I'd love to connect.";
    await tapText(tester, note);
    await tapText(tester, 'Send request');
    expect(find.text('Request sent'), findsOneWidget);

    await tapText(tester, 'Changed your mind? Undo');

    expect(server.intros.last['status'], 'Withdrawn');
    expect(find.text('Request sent'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, note);
  });

  testWidgets('a half-written note is still there after closing the sheet', (tester) async {
    await signedIn(tester);
    await openMore(tester);
    await tapText(tester, 'Directory');
    await tapText(tester, 'Kwesi Boateng');
    await tapText(tester, 'Ask Kwesi for an introduction');
    await tester.enterText(find.byType(TextField), 'We met at homecoming and');
    await tester.pumpAndSettle();
    await tapText(tester, 'Not now');
    expect(find.byType(TextField), findsNothing);

    await tapText(tester, 'Ask Kwesi for an introduction');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'We met at homecoming and',
    );
  });

  testWidgets('a waiting request has its Withdraw button on the page, and it asks first', (
    tester,
  ) async {
    final server = await signedIn(tester);
    await openMore(tester);
    await tapText(tester, 'Directory');
    await tapText(tester, 'Kwesi Boateng');
    await tapText(tester, 'Ask Kwesi for an introduction');
    await tapText(tester, "We're from the same programme and I'd love to connect.");
    await tapText(tester, 'Send request');
    await tapText(tester, 'See your requests');
    await tapText(tester, 'No reply yet');

    await tapText(tester, 'Withdraw request');
    expect(find.text('Withdraw your request?'), findsOneWidget);
    await tapText(tester, 'Withdraw');

    expect(server.intros.last['status'], 'Withdrawn');
    expect(find.text('Request withdrawn.'), findsOneWidget);
  });

  test('notification links to connections open in the app', () {
    expect(appRouteFor('https://slug-a.example.test/connections/i1'), Routes.conversation('i1'));
    expect(appRouteFor('/connections?tab=requests'), Routes.connectionsRequests);
    expect(appRouteFor('/connections'), Routes.connections);
  });
}

/// A chat whose sends wait until the test says how they went.
class _Flaky implements IntroductionsRepository {
  final sent = <String>[];
  Completer<IntroMessage>? _pending;

  void fail() => _pending!.completeError(Exception('offline'));
  void succeed() => _pending!.complete(
    IntroMessage(id: 'saved', createdAt: DateTime.now().toUtc(), mine: true, body: sent.last),
  );

  @override
  Future<IntroDetail> open(String id, {DateTime? after, DateTime? before, int? limit}) async =>
      IntroDetail(
        canSend: true,
        item: IntroItem(
          id: 'c',
          status: 'Accepted',
          createdAt: DateTime(2026),
          other: const IntroPerson(id: 'o', name: 'Esi Sarpong'),
        ),
      );

  @override
  Future<IntroMessage> send(String id, String body) {
    sent.add(body);
    return (_pending = Completer<IntroMessage>()).future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
