import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/viewer/open_link.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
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

  Future<FakeMemberServer> openResources(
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
          linkViewerProvider.overrideWithValue(
            (target) => Scaffold(body: Text('Viewing ${target.kind.name}: ${target.uri}')),
          ),
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    if (disabled.isEmpty) await tapText(tester, 'Resources');
    return server;
  }

  testWidgets('the library lists each item with its category, kind and use', (tester) async {
    await openResources(tester);

    expect(find.text('Environmental, Health and Safety Guidelines for Mining'), findsOneWidget);
    expect(find.textContaining('PDF · Added'), findsOneWidget);
    expect(find.textContaining('214 downloads'), findsOneWidget);
    expect(find.textContaining('129 views'), findsOneWidget);
    expect(find.text('Technical'), findsWidgets);
    expect(find.text('Women in Mining'), findsOneWidget);
  });

  testWidgets('a category narrows the list and is sent to the server', (tester) async {
    final server = await openResources(tester);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Scholarship'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Scholarship'));
    await tester.pumpAndSettle();

    expect(server.resourceQueries.last['category'], 'Scholarship');
    expect(find.text("Commonwealth Master's Scholarships"), findsOneWidget);
    expect(find.text('Before your interview: body language'), findsNothing);
  });

  testWidgets('a search with no match offers to clear the filters', (tester) async {
    await openResources(tester);

    await tester.enterText(find.byType(TextField), 'geology field trip');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Before your interview: body language'), findsOneWidget);
  });

  testWidgets('a file opens with what it is, when it was added and how to get it', (tester) async {
    await openResources(tester);

    await tapText(tester, 'Environmental, Health and Safety Guidelines for Mining');

    expect(find.text('About this resource'), findsOneWidget);
    expect(find.textContaining('1 Nov'), findsOneWidget);
    expect(find.text('www.ifc.org'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Open PDF'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Open PDF'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Viewing pdf: https://www.ifc.org/content/dam/ifc/doc/2000/2007-mining-ehs-guidelines-en.pdf',
      ),
      findsOneWidget,
    );
  });

  testWidgets("a group's resource says only its members see it", (tester) async {
    await openResources(tester);

    await tapText(tester, "Commonwealth Master's Scholarships");

    expect(find.text('Shared in Women in Mining. Only its members can see it.'), findsOneWidget);
    expect(find.text('cscuk.fcdo.gov.uk'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Open link'), findsOneWidget);

    // A bare address opens over https, in the app.
    await tester.tap(find.widgetWithText(FilledButton, 'Open link'));
    await tester.pumpAndSettle();
    expect(find.text('Viewing web: https://cscuk.fcdo.gov.uk/scholarships'), findsOneWidget);
  });

  testWidgets('a video is watched, and an item with nothing to open says so', (tester) async {
    await openResources(tester);

    await tapText(tester, 'Before your interview: body language');
    expect(find.widgetWithText(FilledButton, 'Watch video'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Watch video'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Viewing video: https://www.youtube.com/watch'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('Viewing video'))).pop();
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapText(tester, 'Chapter constitution draft');
    expect(find.text('No description was added.'), findsOneWidget);
    expect(find.textContaining('nothing to open yet'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('a community with resources switched off has no Resources in More', (tester) async {
    await openResources(tester, disabled: ['Resources']);
    expect(find.text('Resources'), findsNothing);
    expect(find.text('Forum'), findsOneWidget);
  });

  test('resource notifications open the resource in the app', () {
    expect(appRouteFor('https://slug-a.example.test/resources/r1'), Routes.resource('r1'));
    expect(appRouteFor('/resources'), Routes.resources);
  });
}
