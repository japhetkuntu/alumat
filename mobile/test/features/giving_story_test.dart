import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/give/presentation/giving_story_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Contribution paid(String campaign, double amount, int year) => Contribution(
    id: '$campaign-$amount-$year',
    campaignId: campaign,
    campaignTitle: campaign,
    amount: amount,
    status: 'Successful',
    createdAt: DateTime(year, 6),
  );

  test('adds up by cause, biggest first', () {
    final story = GivingStory([
      paid('Library', 100, 2025),
      paid('Dues', 150, 2026),
      paid('Library', 400, 2026),
    ], thisYear: 2026);

    expect(story.total, 650);
    expect(story.payments, 3);
    expect(
      [for (final c in story.causes) (c.title, c.total, c.payments)],
      [('Library', 500, 2), ('Dues', 150, 1)],
    );
  });

  test('keeps the quiet years between gifts', () {
    final story = GivingStory([paid('A', 50, 2023), paid('A', 70, 2026)], thisYear: 2026);
    expect(story.years, [(2023, 50), (2024, 0), (2025, 0), (2026, 70)]);
  });

  test('shows six years at most, but remembers when it began', () {
    final story = GivingStory([paid('A', 50, 2015), paid('A', 70, 2026)], thisYear: 2026);
    expect(story.firstYear, 2015);
    expect(story.years.map((y) => y.$1), [2021, 2022, 2023, 2024, 2025, 2026]);
    expect(story.total, 120);
  });
}
