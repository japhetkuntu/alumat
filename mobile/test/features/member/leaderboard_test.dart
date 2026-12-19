import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/features/leaderboard/domain/leaderboard_models.dart';
import 'package:alumunion_app/features/leaderboard/presentation/leaderboard_screen.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> signedIn(
    WidgetTester tester, {
    List<String> disabled = const [],
    String? yearMode,
    void Function(FakeMemberServer)? setUp,
  }) async {
    tester.view.physicalSize = const Size(1206, 2622); // iPhone 17 Pro at 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer(disabledFeatures: disabled, graduationYearMode: yearMode);
    setUp?.call(server);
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

  Future<void> openLeaderboard(WidgetTester tester) async {
    await openMore(tester);
    await tester.ensureVisible(find.text('Leaderboard'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Leaderboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leaderboard'));
    await tester.pumpAndSettle();
  }

  testWidgets("the member's own year is pinned, with what would move it up", (tester) async {
    await signedIn(tester);
    await openLeaderboard(tester);

    expect(
      find.text('If 2 more members pay their dues, Class of 2020 moves up to 1st.'),
      findsOneWidget,
    );
    expect(find.textContaining('3rd'), findsOneWidget);
    expect(find.textContaining('of 4'), findsOneWidget);
    expect(find.text('8 of 13 paid dues'), findsOneWidget);
  });

  testWidgets('every year is listed in the order the server ranked them', (tester) async {
    await signedIn(tester);
    await openLeaderboard(tester);

    final years = ['Class of 2016', 'Class of 2018', 'Class of 2020', 'Class of 2012'];
    // In the list, not on the podium above it.
    final list = find.byType(PanelList);
    await tester.scrollUntilVisible(
      find.descendant(of: list, matching: find.text(years.last)),
      120,
    );
    final tops = [
      for (final y in years)
        tester.getTopLeft(find.descendant(of: list, matching: find.text(y))).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(find.text('71%'), findsNWidgets(2)); // on the podium, and in the list
    expect(find.text('7 members · 8 RSVPs'), findsOneWidget);
    expect(find.text('GH₵1,050 given'), findsOneWidget);
  });

  testWidgets("a year whose total would be one person's giving shows no amount", (tester) async {
    await signedIn(tester);
    await openLeaderboard(tester);

    await tester.scrollUntilVisible(find.text('Class of 2012'), 200);
    expect(find.text('1 member · 0 RSVPs'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('at least three of its members'), 200);
    expect(find.textContaining('at least three of its members'), findsOneWidget);
  });

  testWidgets('with no year groups to rank, it says how ranking starts', (tester) async {
    await signedIn(tester, setUp: (s) => s.leaderboard = []);
    await openLeaderboard(tester);
    expect(find.text('No one to rank yet'), findsOneWidget);
  });

  testWidgets('a community without the leaderboard, or without years, has no row for it', (
    tester,
  ) async {
    await signedIn(tester, disabled: ['Leaderboard']);
    await openMore(tester);
    expect(find.text('Leaderboard'), findsNothing);
  });

  testWidgets('a community that does not use years has no row for it either', (tester) async {
    await signedIn(tester, yearMode: 'Off');
    await openMore(tester);
    expect(find.text('Leaderboard'), findsNothing);
  });

  group('what would move a year up', () {
    YearGroupStanding year(int y, int paid, int of) => YearGroupStanding(
      yearGroup: y,
      totalMembers: of,
      membershipPaidCount: paid,
      membershipRate: (paid / of * 1000).round() / 10,
    );

    test('the fewest members that clearly pass the year above', () {
      final board = [year(2014, 9, 10), year(2019, 8, 10), year(2020, 7, 10)];
      expect(
        climbNudge(board, 2, '2020'),
        'If 2 more members pay their dues, 2020 moves up to 2nd.',
      );
    });

    test('one member is singular', () {
      final board = [year(2014, 7, 10), year(2020, 7, 10)];
      expect(
        climbNudge(board, 1, '2020'),
        'If 1 more member pays their dues, 2020 moves up to 1st.',
      );
    });

    test('nothing is promised when dues alone cannot do it', () {
      final board = [year(2014, 10, 10), year(2020, 7, 10)];
      expect(climbNudge(board, 1, '2020'), isNull);
    });

    test('nothing is said before anyone has paid', () {
      expect(climbNudge([year(2014, 0, 10), year(2020, 0, 10)], 1, '2020'), isNull);
    });

    test('the leading year is told so', () {
      expect(
        climbNudge([year(2020, 7, 10), year(2014, 2, 10)], 0, '2020'),
        contains('in the lead'),
      );
    });
  });

  test('ranks read as ordinals', () {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111].map(Format.ordinal), [
      '1st',
      '2nd',
      '3rd',
      '4th',
      '11th',
      '12th',
      '13th',
      '21st',
      '22nd',
      '23rd',
      '101st',
      '111th', //
    ]);
  });

  test('notification links open the leaderboard', () {
    expect(appRouteFor('/leaderboard'), Routes.leaderboard);
  });
}
