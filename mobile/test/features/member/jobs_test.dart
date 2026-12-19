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
  Future<FakeMemberServer> openJobs(WidgetTester tester, {List<String> disabled = const []}) async {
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
      await tester.ensureVisible(find.text('Jobs'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Jobs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jobs'));
      await tester.pumpAndSettle();
    }
    return server;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    // Long forms build lazily: scroll until the text exists before bringing it into view.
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

  testWidgets('the board lists open jobs and says which close soon', (tester) async {
    await openJobs(tester);

    expect(find.text('Graduate Mining Engineer'), findsOneWidget);
    expect(find.text('Gold Fields Ghana · Tarkwa'), findsOneWidget);
    expect(find.text('Closes in 3 days'), findsOneWidget);
    expect(find.text('Postgraduate Scholarship in Geology'), findsOneWidget);
    expect(find.text('Class of 2015'), findsOneWidget);
  });

  testWidgets('a type or a search asks the server for just those jobs', (tester) async {
    final server = await openJobs(tester);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Scholarship'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Scholarship'));
    await tester.pumpAndSettle();
    expect(server.jobQueries.last['type'], 'Scholarship');
    expect(find.text('Graduate Mining Engineer'), findsNothing);
    expect(find.text('Postgraduate Scholarship in Geology'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tarkwa');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(server.jobQueries.last['search'], 'tarkwa');
    expect(server.jobQueries.last.containsKey('type'), isFalse);
    expect(find.text('Postgraduate Scholarship in Geology'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nothing like this');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('No jobs match'), findsOneWidget);
    await tapText(tester, 'Clear filters');
    expect(find.text('Graduate Mining Engineer'), findsOneWidget);
  });

  testWidgets('a job shows its details and a way to apply, or says there is none', (tester) async {
    await openJobs(tester);
    await tapText(tester, 'Graduate Mining Engineer');

    expect(find.text('Gold Fields Ghana'), findsOneWidget);
    expect(find.text('Tarkwa'), findsOneWidget);
    expect(find.textContaining('Closes in 3 days'), findsOneWidget);
    expect(
      find.textContaining('Join the planning team on site.', findRichText: true),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Apply'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapText(tester, 'Postgraduate Scholarship in Geology');
    expect(find.text('Apply'), findsNothing);
    expect(find.textContaining('No link to apply'), findsOneWidget);
    expect(find.textContaining('No details were added'), findsOneWidget);
  });

  testWidgets('a job can be reported with a reason', (tester) async {
    final server = await openJobs(tester);
    await tapText(tester, 'Graduate Mining Engineer');

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Report job');
    expect(find.text('Report this job'), findsOneWidget);
    await tapText(tester, 'Scam or fraud');
    await tapText(tester, 'Send report');

    expect(server.reports.single, {
      'entityType': 'Job',
      'entityId': 'j1',
      'entityTitle': 'Graduate Mining Engineer',
      'reason': 'Scam or fraud',
    });
  });

  testWidgets('suggesting an opportunity checks the fields and sends it for review', (
    tester,
  ) async {
    final server = await openJobs(tester);
    await tapText(tester, 'Suggest');

    await tapText(tester, 'Send for review');
    expect(find.text('Give it a title of 3 to 120 characters'), findsOneWidget);
    expect(find.text('Say who is offering it'), findsOneWidget);
    expect(server.suggestions, isEmpty);

    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Summer internship');
    await tester.enterText(find.widgetWithText(TextField, 'Offered by'), 'Newmont');
    await tester.enterText(
      find.widgetWithText(TextField, 'Link to apply or learn more (optional)'),
      'not a link',
    );
    await tapText(tester, 'Send for review');
    expect(find.textContaining('Enter a web link'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Link to apply or learn more (optional)'),
      'newmont.example.com/interns',
    );
    await tapText(tester, 'Full-time');
    await tapText(tester, 'Internship');
    await tapText(tester, 'Send for review');

    expect(server.suggestions.single, {
      'title': 'Summer internship',
      'company': 'Newmont',
      'type': 'Internship',
      'location': '',
      'applyUrl': 'https://newmont.example.com/interns',
    });
    expect(find.textContaining('An administrator will review it'), findsOneWidget);
    expect(find.text('Jobs'), findsOneWidget);
  });

  testWidgets('the server saying no to a suggestion is shown on the form', (tester) async {
    final server = await openJobs(tester);
    server.suggestions.addAll([{}, {}, {}]);
    await tapText(tester, 'Suggest');
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Volunteer tutors');
    await tester.enterText(find.widgetWithText(TextField, 'Offered by'), 'Old students');
    await tapText(tester, 'Send for review');

    expect(find.textContaining('3 suggestions waiting for review'), findsOneWidget);
    expect(server.suggestions, hasLength(3));
  });

  testWidgets('a community with jobs switched off has no Jobs in More', (tester) async {
    await openJobs(tester, disabled: ['Jobs']);
    expect(find.text('Jobs'), findsNothing);
    expect(find.text('Forum'), findsOneWidget);
  });

  test('job notifications open the job in the app', () {
    expect(appRouteFor('https://slug-a.example.test/jobs/j1'), Routes.job('j1'));
    expect(appRouteFor('/jobs'), Routes.jobs);
  });
}
