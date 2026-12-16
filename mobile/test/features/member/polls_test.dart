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

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openPolls(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Polls and elections');
  }

  testWidgets('More lists polls only when the institution has them', (tester) async {
    await signedIn(tester, disabled: ['Polls']);
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    expect(find.text('Polls and elections'), findsNothing);
  });

  testWidgets('lists polls by what they need from the member', (tester) async {
    await signedIn(tester);
    await openPolls(tester);
    expect(find.text('Your vote is needed'), findsOneWidget);
    expect(find.text('2027 National Executive Election'), findsOneWidget);
    expect(find.text('Vote now'), findsOneWidget);
    expect(find.text('Opens soon'), findsWidgets);
    expect(find.text('Finished'), findsOneWidget);
    expect(find.text('Results are in'), findsOneWidget);
  });

  testWidgets('votes one position at a time, reviews, and submits the whole ballot', (
    tester,
  ) async {
    final server = await signedIn(tester);
    await openPolls(tester);
    await tapText(tester, '2027 National Executive Election');
    expect(find.text('Before you vote'), findsOneWidget);
    await tapText(tester, 'Start voting');

    expect(find.text('Position 1 of 2'), findsOneWidget);
    // Next waits for an answer.
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Next')).onPressed,
      isNull,
    );
    await tapText(tester, 'Adwoa Bonsu');
    await tapText(tester, 'Next');

    expect(find.text('Position 2 of 2'), findsOneWidget);
    expect(find.text('The only aspirant'), findsOneWidget);
    await tapText(tester, 'Yes');
    await tapText(tester, 'Review my ballot');

    expect(find.text('Check your ballot'), findsOneWidget);
    expect(find.text('Adwoa Bonsu'), findsOneWidget);
    expect(find.text('Yes for Afia Mensah'), findsOneWidget);
    // Change goes back to the position and keeps the answer.
    await tester.tap(find.text('Change').first);
    await tester.pumpAndSettle();
    expect(find.text('Position 1 of 2'), findsOneWidget);
    await tapText(tester, 'Abstain: I do not want to vote for this position');
    await tapText(tester, 'Next');
    await tapText(tester, 'Review my ballot');
    expect(find.text('Abstain'), findsOneWidget);

    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Submit my vote')).onPressed,
      isNull,
    );
    await tapText(
      tester,
      'I have checked my answers. I understand that my vote is final and cannot be changed.',
    );
    await tapText(tester, 'Submit my vote');

    expect(server.ballots['p1'], [
      {'positionId': 'pos-president', 'aspirantId': null, 'choice': 'Abstain'},
      {'positionId': 'pos-treasurer', 'aspirantId': 'a-afia', 'choice': 'Yes'},
    ]);
    expect(find.text('Your vote is in'), findsOneWidget);
    expect(find.text('Submit my vote'), findsNothing);
  });

  testWidgets('a closed poll shows the receipt and the results', (tester) async {
    await signedIn(tester);
    await openPolls(tester);
    await tapText(tester, 'Constitution amendment: two-year executive terms');
    expect(find.text('Voting closed'), findsOneWidget);
    expect(find.text('Your vote is in'), findsOneWidget);
    expect(find.text('97 of 150 members voted · 65% turnout'), findsOneWidget);
    expect(find.text('66% · 55'), findsOneWidget);
    expect(find.text('Passed: more Yes than No.'), findsOneWidget);
    expect(find.text('14 members abstained'), findsOneWidget);
  });

  testWidgets('a poll that has not opened shows its aspirants', (tester) async {
    await signedIn(tester);
    await openPolls(tester);
    await tapText(tester, 'Class of 2020 representative');
    expect(find.text('Meet the aspirants'), findsOneWidget);
    expect(find.text('Esther Dogbe'), findsOneWidget);
    expect(find.text('Start voting'), findsNothing);
  });

  test('poll notifications open the poll', () {
    expect(appRouteFor('/polls/p1'), Routes.poll('p1'));
    expect(appRouteFor('/polls'), Routes.polls);
  });
}
