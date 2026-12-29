import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/lines_text.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// A rounded progress bar in the community's colour, which fills up as it appears.
class ProgressLine extends StatelessWidget {
  const ProgressLine(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => LinearProgressIndicator(
      value: v,
      minHeight: 8,
      backgroundColor: AppColors.muted,
      borderRadius: BorderRadius.circular(4),
    ),
  );
}

/// How long is left to give, in words a person would use.
String deadlineText(DateTime deadline, [DateTime? now]) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final days = DateUtils.dateOnly(deadline.toLocal()).difference(today).inHours ~/ 24;
  return switch (days) {
    0 => 'last day today',
    1 => 'ends tomorrow',
    > 1 && <= 30 => '$days days left',
    < 0 => 'was due ${Format.date(deadline)}',
    _ => 'ends ${Format.date(deadline)}',
  };
}

/// The date under an amount. Dues are owed by it; a fundraiser only ends on it, and one that is
/// still open afterwards still takes gifts, so it must not read as overdue.
String deadlineLabel(Campaign c, [DateTime? now]) {
  final passed = c.deadline.isBefore(now ?? DateTime.now());
  final word = passed ? 'Was due' : (c.isMembershipCampaign ? 'Due' : 'Ends');
  return '$word ${Format.date(c.deadline)}';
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

/// "or GH₵10.00 a month, GH₵1,000.00 for life", for dues that can be paid other ways than the year at once.
String? otherDuesPrices(Campaign c, {required bool pensioner}) {
  final monthly = c.monthlyFor(pensioner: pensioner);
  final lifetime = c.lifetimeFor(pensioner: pensioner);
  final parts = [
    if (monthly != null) '${Format.moneyFit(monthly)} a month',
    if (lifetime != null) '${Format.moneyFit(lifetime)} for life',
  ];
  return parts.isEmpty ? null : 'or ${parts.join(', ')}';
}

/// Where the member stands with a campaign, if anywhere.
Tag? paymentTag(Campaign c, Contribution? latest, {required bool paid}) {
  if (latest?.isPending ?? false) return const Tag('Payment processing', tone: TagTone.warning);
  if (c.isMembershipCampaign) {
    // A month paid some time ago isn't these dues paid: the server says which are settled.
    final settled = paid || ((latest?.isSuccessful ?? false) && latest?.duesPlan != 'Monthly');
    return settled ? const Tag('Paid', tone: TagTone.success) : null;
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
    final primary = theme.colorScheme.primary;
    final c = campaign;
    final image = c.bannerImageUrl;
    final empty = ColoredBox(
      color: Color.alphaBlend(primary.withValues(alpha: 0.10), AppColors.surface),
      child: Center(
        child: Icon(
          c.isMembershipCampaign ? Icons.badge_rounded : Icons.volunteer_activism,
          size: 40,
          color: primary,
        ),
      ),
    );
    final hasImage = image != null && image.isNotEmpty;
    return Panel(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Every card has the picture area, the same number of lines and the bar's space, so they are all one height.
          SizedBox(
            height: 156,
            child: hasImage
                ? CachedNetworkImage(
                    imageUrl: image,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                    errorWidget: (_, _, _) => empty,
                  )
                : empty,
          ),
          Padding(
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall,
                          ),
                          const SizedBox(height: 2),
                          LinesText(c.title, lines: 2, style: theme.textTheme.titleMedium),
                        ],
                      ),
                    ),
                    if (tag != null) ...[const SizedBox(width: Gap.sm), tag!],
                  ],
                ),
                const SizedBox(height: Gap.md),
                if (c.openEnded) const SizedBox(height: 8) else ProgressLine(c.progress),
                const SizedBox(height: Gap.sm),
                LinesText(
                  '${campaignProgressText(c)} · '
                  '${c.ended ? 'ended ${Format.date(c.deadline)}' : deadlineText(c.deadline)}',
                  lines: 2,
                  style: theme.textTheme.bodySmall?.copyWith(fontFeatures: tabularFigures),
                ),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: FitText(
                        c.ended
                            ? 'Ended'
                            : c.pledgersOnly
                            ? (c.takesPledges ? 'Pledge first' : 'Pledgers only')
                            : amount > 0
                            ? Format.moneyFit(amount)
                            : 'You choose',
                        style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 10),
                      decoration: BoxDecoration(
                        color: c.openToAll ? primary : AppColors.muted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        c.isMembershipCampaign
                            ? 'View dues'
                            : c.openToAll
                            ? 'Give'
                            : 'View',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: c.openToAll ? theme.colorScheme.onPrimary : AppColors.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
