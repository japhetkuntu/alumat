import 'dart:async';

import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The ways a member can pay a year of dues, one of them picked: the year, some months, or once for life.
class DuesPlans extends StatelessWidget {
  const DuesPlans({
    required this.options,
    required this.choice,
    required this.onChanged,
    super.key,
  });

  final DuesOptions options;
  final DuesChoice? choice;
  final ValueChanged<DuesChoice> onChanged;

  void _pick(DuesPlan plan, int months) {
    unawaited(HapticFeedback.selectionClick());
    onChanged(DuesChoice(plan, months));
  }

  @override
  Widget build(BuildContext context) {
    final months = choice?.months ?? options.startingMonths;
    final year = options.year;
    return Column(
      children: [
        for (final plan in options.plans)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: _PlanCard(
              selected: choice?.plan == plan,
              onTap: () => _pick(plan, months),
              title: switch (plan) {
                DuesPlan.yearly => options.partOfYear ? 'Rest of the year' : 'Full year',
                DuesPlan.monthly => 'By month',
                DuesPlan.lifetime => 'Once for life',
              },
              price: switch (plan) {
                DuesPlan.yearly => Format.money(options.yearAmount ?? 0),
                DuesPlan.monthly => '${Format.money(options.monthlyAmount ?? 0)} a month',
                DuesPlan.lifetime => Format.money(options.lifetimeAmount ?? 0),
              },
              note: switch (plan) {
                DuesPlan.yearly =>
                  options.partOfYear
                      ? 'Covers ${monthSpan(options.unpaidMonths)}${year == null ? '' : ' $year'}.'
                      : 'Covers all of ${year ?? 'the year'}.',
                DuesPlan.monthly => 'Pay one month or several, and renew when they run out.',
                DuesPlan.lifetime => 'Settles every year of dues. You never pay again.',
              },
              child: plan == DuesPlan.monthly && choice?.plan == plan
                  ? _MonthStepper(
                      months: months,
                      most: options.reachesYear(months) ? months : options.unpaidMonths.length,
                      covers: options.yearIsCheaper(months)
                          ? "Settles ${monthSpan(options.unpaidMonths)} at the year's price"
                          : monthSpan(options.unpaidMonths.take(months).toList()),
                      onChanged: (m) => _pick(DuesPlan.monthly, m),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.selected,
    required this.onTap,
    required this.title,
    required this.price,
    required this.note,
    this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final String title;
  final String price;
  final String note;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      duration: still ? Duration.zero : const Duration(milliseconds: 200),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: selected
            ? Color.alphaBlend(primary.withValues(alpha: 0.07), AppColors.surface)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(Corner.card),
        border: Border.all(color: selected ? primary : Colors.transparent, width: 1.5),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              selected: selected,
              inMutuallyExclusiveGroup: true,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(Gap.lg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        selected ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: selected ? primary : AppColors.mutedForeground,
                        size: 22,
                      ),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                spacing: Gap.md,
                                runSpacing: 2,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(title, style: theme.textTheme.titleMedium),
                                  Text(
                                    price,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontFeatures: tabularFigures,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(note, style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: still ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: child ?? const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthStepper extends StatelessWidget {
  const _MonthStepper({
    required this.months,
    required this.most,
    required this.covers,
    required this.onChanged,
  });

  final int months;
  final int most;
  final String covers;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, Gap.md),
      child: Row(
        children: [
          IconButton.filledTonal(
            tooltip: 'One month fewer',
            onPressed: months > 1 ? () => onChanged(months - 1) : null,
            icon: const Icon(Icons.remove),
          ),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  Text(
                    months == 1 ? '1 month' : '$months months',
                    style: theme.textTheme.titleMedium?.copyWith(fontFeatures: tabularFigures),
                  ),
                  Text(covers, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'One month more',
            onPressed: months < most ? () => onChanged(months + 1) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
