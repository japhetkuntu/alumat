import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:material_ui/material_ui.dart';

/// A thin, square progress bar in the community's colour.
class ProgressLine extends StatelessWidget {
  const ProgressLine(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 4,
    child: LinearProgressIndicator(
      value: value,
      backgroundColor: AppColors.muted,
      borderRadius: BorderRadius.zero,
    ),
  );
}

/// "GH₵1,200 raised of GH₵5,000", "42 of 150 members paid", or, with no target, "GH₵800 raised so far".
String campaignProgressText(Campaign c) {
  if (c.isMembershipCampaign) {
    final eligible = c.totalEligibleMembers;
    return eligible == null
        ? '${c.paidCount} members paid'
        : '${c.paidCount} of $eligible members paid';
  }
  if (c.openEnded) return '${Format.moneyFit(c.collectedAmount)} raised so far';
  return '${Format.moneyFit(c.collectedAmount)} raised of ${Format.moneyFit(c.targetAmount)}';
}

/// Where the member stands with a campaign, if anywhere.
Tag? paymentTag(Campaign c, Contribution? latest, {required bool paid}) {
  if (latest?.isPending ?? false) return const Tag('Payment processing', tone: TagTone.warning);
  if (c.isMembershipCampaign && (paid || (latest?.isSuccessful ?? false))) {
    return const Tag('Paid', tone: TagTone.success);
  }
  if (paid || (latest?.isSuccessful ?? false)) return const Tag('You gave', tone: TagTone.success);
  return null;
}

class CampaignTile extends StatelessWidget {
  const CampaignTile({
    required this.campaign,
    required this.amount,
    required this.onTap,
    this.tag,
    super.key,
  });

  final Campaign campaign;

  /// What the member is asked to give; zero when they choose.
  final double amount;
  final Tag? tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = campaign;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          if (c.isMembershipCampaign) 'Membership dues',
                          ?c.communityName,
                        ].join(' · ').ifEmpty('Fundraiser'),
                        style: theme.textTheme.labelSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(c.title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 15)),
                    ],
                  ),
                ),
                const SizedBox(width: Gap.md),
                Text(
                  amount > 0 ? Format.moneyFit(amount) : 'You choose',
                  style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
                ),
              ],
            ),
            const SizedBox(height: Gap.md),
            if (!c.openEnded) ...[ProgressLine(c.progress), const SizedBox(height: 6)],
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${campaignProgressText(c)} · due ${Format.date(c.deadline)}',
                    style: theme.textTheme.bodySmall?.copyWith(fontFeatures: tabularFigures),
                  ),
                ),
                if (tag != null) ...[const SizedBox(width: Gap.sm), tag!],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
