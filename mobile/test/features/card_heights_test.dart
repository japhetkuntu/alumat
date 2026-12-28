import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/give/presentation/campaign_tile.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/spotlights/domain/spotlight_models.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlight_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _long =
    'Help us rebuild the main library reading room and restock every shelf with current '
    'textbooks in mining, geomatics and petroleum engineering before the new term starts';

/// Lays the cards out one under another at phone width and gives the height each one took.
Future<Set<double>> _heights(WidgetTester tester, List<Widget> cards, double scale) async {
  tester.view.physicalSize = const Size(375, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(375, 6000), textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, c) in cards.indexed)
                  Padding(
                    padding: const EdgeInsets.all(Gap.sm),
                    child: KeyedSubtree(key: ValueKey(i), child: c),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
  expect(tester.takeException(), isNull);
  return {for (var i = 0; i < cards.length; i++) tester.getSize(find.byKey(ValueKey(i))).height};
}

void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('fundraisers and dues are one height at text size $scale', (tester) async {
      Widget tile(Campaign c, {double amount = 0, Tag? tag}) =>
          CampaignTile(campaign: c, amount: amount, tag: tag, onTap: () {});
      final deadline = DateTime(2099, 3, 31);
      final heights = await _heights(tester, [
        tile(Campaign(id: 'a', title: 'Dues', deadline: deadline, isMembershipCampaign: true)),
        tile(Campaign(id: 'b', title: 'Pool', deadline: deadline, collectedAmount: 20)),
        tile(
          Campaign(
            id: 'c',
            title: _long,
            deadline: deadline,
            targetAmount: 2000000,
            collectedAmount: 1250000,
            communityName: _long,
          ),
          amount: 1250,
          tag: const Tag('Payment processing', tone: TagTone.warning),
        ),
      ], scale);
      expect(heights, hasLength(1));
    });

    testWidgets('stories are one height at text size $scale', (tester) async {
      Widget card(Spotlight s) => SpotlightCard(spotlight: s, onTap: () {});
      final heights = await _heights(tester, [
        card(Spotlight(id: 'a', title: 'Promoted', createdAt: DateTime(2026), memberName: 'Ama')),
        card(
          Spotlight(
            id: 'b',
            title: _long,
            createdAt: DateTime(2026),
            memberName: 'Kwabena Appiah',
            memberGraduationYear: 2012,
            story: '$_long. $_long. $_long.',
            featuredMonth: DateTime(2026, 11),
          ),
        ),
      ], scale);
      expect(heights, hasLength(1));
    });
  }
}
