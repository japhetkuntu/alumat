import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// What the member owes and has given. Paying in the app arrives with payments; until then the
/// button hands over to the web portal, which already takes payment.
class GiveScreen extends ConsumerWidget {
  const GiveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final dues = ref.watch(unpaidDuesProvider);
    final summary = ref.watch(contributionSummaryProvider).value;
    final pensioner = ref.watch(myProfileProvider).value?.isPensioner ?? false;

    void openWeb() {
      final slug = ref.read(sessionControllerProvider).value?.current?.institution.slug;
      if (slug != null) {
        openExternal(context, ref.read(appConfigProvider).institutionWebUrl(slug, 'contributions'));
      }
    }

    Future<void> refresh() async {
      ref
        ..invalidate(unpaidDuesProvider)
        ..invalidate(contributionSummaryProvider);
      await ref.read(unpaidDuesProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Give')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xxl),
          children: [
            if (summary != null)
              Panel(
                child: Row(
                  children: [
                    Expanded(
                      child: _Figure('Given this year', Format.moneyFit(summary.totalPaidThisYear)),
                    ),
                    Expanded(child: _Figure('Given in total', Format.moneyFit(summary.totalPaid))),
                  ],
                ),
              ),
            const SizedBox(height: Gap.xl),
            const SectionHeader('Dues to pay'),
            switch (dues) {
              AsyncValue(:final value?) when value.isEmpty => const Panel(
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: AppColors.success),
                    SizedBox(width: Gap.md),
                    Expanded(child: Text("You're up to date with your dues.")),
                  ],
                ),
              ),
              AsyncValue(:final value?) => PanelList(
                children: [
                  for (final c in value)
                    ListTile(
                      title: Text(c.title),
                      subtitle: Text('Due ${Format.date(c.deadline)}'),
                      trailing: Text(
                        Format.money(c.amountFor(pensioner: pensioner)),
                        style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
                      ),
                    ),
                ],
              ),
              AsyncValue(:final error?) => Panel(
                child: ErrorState(error: error, onRetry: refresh, title: "Your dues couldn't load"),
              ),
              _ => const SkeletonScope(child: PanelList(children: [SkeletonRow(leadingSize: 0)])),
            },
            const SizedBox(height: Gap.xl),
            FilledButton(onPressed: openWeb, child: const Text('Pay or give on the web')),
            const SizedBox(height: Gap.sm),
            Text(
              'Paying in the app is coming soon. The web portal opens signed out, so sign in there once.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 6),
        Text(value, style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures)),
      ],
    );
  }
}
