import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/give/presentation/campaign_tile.dart';
import 'package:alumunion_app/features/give/presentation/give_providers.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Dues and fundraisers the member can pay towards, and what they have paid.
class GiveScreen extends ConsumerWidget {
  const GiveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final campaigns = ref.watch(openCampaignsProvider);
    final history = ref.watch(paymentHistoryProvider);
    final summary = ref.watch(contributionSummaryProvider).value;
    final latest = ref.watch(latestPaymentByCampaignProvider);
    final pensioner = ref.watch(myProfileProvider).value?.isPensioner ?? false;
    final paidIds = summary?.paidCampaignIds.toSet() ?? const <String>{};

    Future<void> refresh() async {
      refreshAfterPayment(ref);
      await ref.read(openCampaignsProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Give')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, 0),
          children: [
            if (summary != null) ...[
              Panel(
                padding: EdgeInsets.zero,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _Figure('Given this year', summary.totalPaidThisYear)),
                      const VerticalDivider(width: 1),
                      Expanded(child: _Figure('Given in total', summary.totalPaid)),
                    ],
                  ),
                ),
              ),
              if (summary.totalPaid > 0) ...[
                const SizedBox(height: Gap.md),
                Panel(
                  onTap: () => context.push(Routes.givingStory),
                  child: Row(
                    children: [
                      Icon(Icons.history_rounded, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Text(
                          'See your giving story',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 20),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Gap.xl),
            ],
            const SectionHeader('Dues and fundraisers'),
            switch (campaigns) {
              AsyncValue(:final value?) when value.isEmpty => const Panel(
                child: EmptyState(
                  scene: Scene.give,
                  title: 'Nothing to pay right now',
                  message: 'Dues and fundraisers show here when your community opens them.',
                ),
              ),
              AsyncValue(:final value?) => Column(
                children: [
                  // Fundraisers that have stopped taking money go last.
                  for (final (i, c) in [
                    ...value.where((c) => !c.ended),
                    ...value.where((c) => c.ended),
                  ].indexed)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : Gap.md),
                      child: CampaignTile(
                        campaign: c,
                        amount: c.amountFor(pensioner: pensioner),
                        tag: paymentTag(c, latest[c.id], paid: paidIds.contains(c.id)),
                        onTap: () => context.push(Routes.campaign(c.id)),
                      ),
                    ),
                ],
              ),
              AsyncValue(:final error?) => Panel(
                child: ErrorState(
                  error: error,
                  onRetry: refresh,
                  title: "Dues and fundraisers couldn't load",
                ),
              ),
              _ => const LoadingState(Loading.giving, count: 2),
            },
            const SizedBox(height: Gap.xl),
            const SectionHeader('Payment history'),
            switch (history) {
              AsyncValue(:final value?) when value.items.isEmpty => const Padding(
                padding: EdgeInsets.only(bottom: Gap.xl),
                child: EmptyNote(
                  icon: Icons.receipt_long_rounded,
                  text: 'No payments yet. Payments you make show here, with their receipts.',
                ),
              ),
              AsyncValue(:final value?) => Column(
                children: [
                  PanelList(children: [for (final c in value.items) _PaymentRow(c)]),
                  LoadMoreFooter(
                    list: value,
                    onLoadMore: () => ref.read(paymentHistoryProvider.notifier).loadMore(),
                  ),
                ],
              ),
              AsyncValue(:final error?) => Panel(
                child: ErrorState(
                  error: error,
                  title: "Your payments couldn't load",
                  onRetry: () => ref.invalidate(paymentHistoryProvider),
                ),
              ),
              _ => const SkeletonScope(child: PanelList(children: [SkeletonRow(leadingSize: 0)])),
            },
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);

  final String label;
  final num value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelSmall),
          const SizedBox(height: 6),
          CountUp(
            value,
            format: Format.moneyFit,
            style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
          ),
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow(this.payment);

  final Contribution payment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = payment;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.campaignTitle ?? 'Payment', style: theme.textTheme.titleSmall),
                if (p.duesPeriod != null) Text(p.duesPeriod!, style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text('${Format.date(p.date)} · ${p.methodLabel}', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: Gap.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Format.moneyFit(p.amount),
                style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
              ),
              if (!p.isSuccessful) ...[
                const SizedBox(height: 4),
                if (p.isPending)
                  const Tag('Processing', tone: TagTone.warning)
                else
                  Tag(p.status, tone: TagTone.danger),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
