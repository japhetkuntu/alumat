import 'dart:math' as math;

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/give/data/give_repository.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/give/presentation/campaign_tile.dart';
import 'package:alumunion_app/features/give/presentation/give_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Every payment of the member's that went through, however many pages that takes.
final FutureProvider<List<Contribution>> givingHistoryProvider =
    FutureProvider.autoDispose<List<Contribution>>((ref) async {
      final repo = ref.watch(giveRepositoryProvider);
      final all = <Contribution>[];
      for (var page = 1; page <= 30; page++) {
        final result = await repo.contributions(page: page, pageSize: 100);
        all.addAll(result.items);
        if (result.items.isEmpty || all.length >= result.totalCount) break;
      }
      return all.where((c) => c.isSuccessful).toList();
    });

/// What a member's payments add up to: by year, and by what they were for.
class GivingStory {
  factory GivingStory(List<Contribution> payments, {required int thisYear}) {
    final years = <int, double>{};
    final causes = <String, Cause>{};
    var total = 0.0;
    for (final p in payments) {
      final year = p.date.toLocal().year;
      years[year] = (years[year] ?? 0) + p.amount;
      final before = causes[p.campaignId];
      causes[p.campaignId] = Cause(
        campaignId: p.campaignId,
        title: before?.title ?? p.campaignTitle ?? 'Payment',
        total: (before?.total ?? 0) + p.amount,
        payments: (before?.payments ?? 0) + 1,
      );
      total += p.amount;
    }
    final first = years.keys.fold(thisYear, math.min);
    return GivingStory._(
      total: total,
      payments: payments.length,
      firstYear: first,
      // The last six years, with the quiet ones left in: a gap is part of the story.
      years: [for (var y = math.max(first, thisYear - 5); y <= thisYear; y++) (y, years[y] ?? 0)],
      causes: causes.values.toList()..sort((a, b) => b.total.compareTo(a.total)),
    );
  }

  const GivingStory._({
    required this.total,
    required this.payments,
    required this.firstYear,
    required this.years,
    required this.causes,
  });

  final double total;
  final int payments;
  final int firstYear;
  final List<(int, double)> years;
  final List<Cause> causes;
}

class Cause {
  const Cause({
    required this.campaignId,
    required this.title,
    required this.total,
    required this.payments,
  });

  final String campaignId;
  final String title;
  final double total;
  final int payments;
}

class GivingStoryScreen extends ConsumerWidget {
  const GivingStoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(givingHistoryProvider);
    return switch (async) {
      AsyncValue(:final value?) when value.isNotEmpty => _Story(
        GivingStory(value, thisYear: DateTime.now().year),
      ),
      AsyncValue(:final value?) when value.isEmpty => Scaffold(
        appBar: AppBar(title: const Text('Your giving story')),
        body: const SingleChildScrollView(
          child: EmptyState(
            scene: Scene.give,
            title: 'Your story starts with your first gift',
            message:
                'Once you pay dues or give to a fundraiser, this shows what you have given '
                'each year and what it went towards.',
          ),
        ),
      ),
      AsyncValue(:final error?) => Scaffold(
        appBar: AppBar(title: const Text('Your giving story')),
        body: ErrorState(
          error: error,
          title: "Your giving story couldn't load",
          onRetry: () => ref.invalidate(givingHistoryProvider),
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(title: const Text('Your giving story')),
        body: const Padding(
          padding: EdgeInsets.all(Gap.page),
          child: LoadingState(Loading.giving, count: 3),
        ),
      ),
    };
  }
}

class _Story extends StatelessWidget {
  const _Story(this.story);

  final GivingStory story;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onPrimary;
    final soft = on.withValues(alpha: 0.78);
    final top = MediaQuery.paddingOf(context).top;
    final light = ThemeData.estimateBrightnessForColor(on) == Brightness.light;
    final count = story.payments == 1 ? '1 payment' : '${story.payments} payments';
    final causes = story.causes.length == 1 ? '1 cause' : '${story.causes.length} causes';

    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: light ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Stack(
          children: [
            ListView(
              padding: EdgeInsets.only(bottom: Gap.xxl + MediaQuery.paddingOf(context).bottom),
              children: [
                ColoredBox(
                  color: scheme.primary,
                  child: Column(
                    children: [
                      SizedBox(height: top),
                      SizedBox(
                        height: kToolbarHeight,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: BackButton(color: on),
                            ),
                            Text(
                              'Your giving story',
                              style: theme.textTheme.titleMedium?.copyWith(color: on),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.xl),
                        child: Column(
                          children: [
                            Text(
                              "You've given",
                              style: theme.textTheme.bodyMedium?.copyWith(color: soft),
                            ),
                            const SizedBox(height: Gap.xs),
                            SizedBox(
                              height: 62,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: CountUp(
                                  story.total,
                                  format: Format.money,
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    color: on,
                                    fontSize: 48,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: tabularFigures,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: Gap.xs),
                            Text(
                              'since ${story.firstYear} · $count · $causes',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(color: soft),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        height: 28,
                        decoration: BoxDecoration(
                          color: theme.scaffoldBackgroundColor,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader('Year by year'),
                      Panel(child: _YearBars(story.years)),
                      const SizedBox(height: Gap.xl),
                      const SectionHeader('What it went towards'),
                      PanelList(
                        children: [
                          for (final c in story.causes) _CauseRow(cause: c, whole: story.total),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top,
              child: ColoredBox(color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _YearBars extends StatelessWidget {
  const _YearBars(this.years);

  final List<(int, double)> years;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final most = years.fold<double>(0, (m, y) => math.max(m, y.$2));
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (year, amount) in years)
            Expanded(
              child: Semantics(
                label: '$year: ${Format.money(amount)}',
                excludeSemantics: true,
                child: Column(
                  children: [
                    FitText(
                      amount > 0 ? Format.moneyFit(amount, maxChars: 8) : '',
                      style: theme.textTheme.labelSmall?.copyWith(fontFeatures: tabularFigures),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 120,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: 28,
                          height: amount > 0 ? math.max(8, 120 * amount / most * t) : 4,
                          decoration: BoxDecoration(
                            color: amount == 0
                                ? AppColors.muted
                                : amount == most
                                ? primary
                                : primary.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(Corner.small),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    Text('$year', style: theme.textTheme.labelSmall),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CauseRow extends ConsumerWidget {
  const _CauseRow({required this.cause, required this.whole});

  final Cause cause;
  final double whole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // How far everyone's money has taken it. A cause that has since been removed just has no line.
    final campaign = ref.watch(campaignDetailProvider(cause.campaignId)).value;
    return InkWell(
      onTap: () => context.push(Routes.campaign(cause.campaignId)),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(cause.title, style: theme.textTheme.titleSmall)),
                const SizedBox(width: Gap.md),
                Text(
                  Format.moneyFit(cause.total),
                  style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: whole > 0 ? cause.total / whole : 0,
                minHeight: 6,
                backgroundColor: AppColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              cause.payments == 1 ? '1 payment' : '${cause.payments} payments',
              style: theme.textTheme.bodySmall,
            ),
            if (campaign != null && (campaign.collectedAmount > 0 || campaign.paidCount > 0)) ...[
              const SizedBox(height: Gap.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.groups_outlined, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      'Together: ${campaignProgressText(campaign)}',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
