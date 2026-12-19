import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/badges/badges.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

class _Seen implements SeenBadges {
  Set<String> ids = {};

  @override
  Future<Set<String>> read(String owner) async => {...ids};

  @override
  Future<void> write(String owner, Set<String> value) async => ids = value;
}

void main() {
  Map<String, Object?> badge(String id, String type, {int daysAgo = 0}) => {
    'id': id,
    'badgeType': type,
    'earnedAt': DateTime.now().subtract(Duration(days: daysAgo)).toUtc().toIso8601String(),
  };

  Future<_Seen> open(
    WidgetTester tester, {
    List<Map<String, Object?>> badges = const [],
    List<String> disabled = const [],
    _Seen? seen,
    List<Map<String, Object?>> progress = const [],
  }) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = seen ?? _Seen();
    final server = FakeMemberServer(disabledFeatures: disabled)
      ..badges = badges
      ..badgeProgress = progress;
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          seenBadgesProvider.overrideWithValue(store),
          server.override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> openBadges(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Badges'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Badges'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Badges'));
    await tester.pumpAndSettle();
  }

  testWidgets('a badge just earned is celebrated, once', (tester) async {
    final seen = await open(tester, badges: [badge('b1', 'Referrer')]);
    expect(find.text('You earned a badge'), findsOneWidget);
    expect(find.text('Community builder'), findsWidgets);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('You earned a badge'), findsNothing);

    // The next time the app opens.
    await open(tester, badges: [badge('b1', 'Referrer')], seen: seen);
    expect(find.text('You earned a badge'), findsNothing);
  });

  testWidgets('several at once are one celebration, not a queue of them', (tester) async {
    await open(tester, badges: [badge('b1', 'Referrer'), badge('b2', 'FirstContribution')]);
    expect(find.text('You earned a badge'), findsOneWidget);
    expect(find.text('And one more is waiting in your badges.'), findsOneWidget);
  });

  testWidgets('a badge from long ago is not announced', (tester) async {
    final seen = await open(tester, badges: [badge('b1', 'Referrer', daysAgo: 60)]);
    expect(find.text('You earned a badge'), findsNothing);
    expect(seen.ids, {'b1'});
  });

  testWidgets('the badges page says how to get one that is still locked', (tester) async {
    await open(tester, badges: [badge('b1', 'Referrer', daysAgo: 60)]);
    await openBadges(tester);
    expect(find.text('1 of ${badgeKinds.length} earned'), findsOneWidget);

    await tester.ensureVisible(find.text('Super connector'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Super connector'));
    await tester.pumpAndSettle();
    expect(find.text('Bring in five people with your link.'), findsOneWidget);
    expect(find.text('Share your link'), findsOneWidget);
  });

  testWidgets('an earned one opens ready to show off', (tester) async {
    await open(tester, badges: [badge('b1', 'Referrer', daysAgo: 60)]);
    await openBadges(tester);
    await tester.tap(find.text('Community builder'));
    await tester.pumpAndSettle();
    expect(find.text('Show it off'), findsOneWidget);
    expect(find.textContaining('Someone joined because of you.'), findsOneWidget);
  });

  testWidgets('badges that cannot be earned in this community are not offered', (tester) async {
    await open(tester, disabled: ['Referrals', 'Events']);
    await openBadges(tester);
    expect(find.text('Your first badge is waiting'), findsOneWidget);
    expect(find.text('First gift'), findsOneWidget);
    expect(find.text('Community builder'), findsNothing);
    expect(find.text('Regular at events'), findsNothing);
  });

  testWidgets('only what this community awards is offered, with how far along they are', (
    tester,
  ) async {
    await open(
      tester,
      progress: [
        {'badgeType': 'FirstContribution', 'current': 0, 'target': 1},
        {'badgeType': 'Gifts5', 'current': 2, 'target': 5},
      ],
    );
    await openBadges(tester);
    expect(find.text('2 of 5'), findsOneWidget);
    expect(find.text('First gift'), findsOneWidget);
    expect(find.text('2 years strong'), findsNothing);
  });

  test('a badge added to the server later still has a readable name', () {
    expect(badgeKind('TopMentor').title, 'Top Mentor');
  });
}
