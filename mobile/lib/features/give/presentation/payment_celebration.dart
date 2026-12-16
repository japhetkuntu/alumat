import 'dart:math' as math;

import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:material_ui/material_ui.dart';

/// What a payment that has just gone through did for [campaign], in one sentence. [campaign] is as it
/// stood when the member paid.
String? paymentImpact(Campaign campaign, double amount) {
  if (campaign.isMembershipCampaign) {
    final paid = campaign.paidCount + 1;
    final of = campaign.totalEligibleMembers;
    if (paid == 1) return "You're the first to pay these dues.";
    if (of != null && of >= paid) return "You're one of $paid out of $of members who have paid.";
    return "You're one of $paid members who have paid.";
  }
  if (campaign.openEnded) {
    return "That's ${Format.money(campaign.collectedAmount + amount)} raised so far, with you in it.";
  }
  final before = _percent(campaign.collectedAmount, campaign.targetAmount);
  final after = _percent(campaign.collectedAmount + amount, campaign.targetAmount);
  if (campaign.collectedAmount < campaign.targetAmount &&
      campaign.collectedAmount + amount >= campaign.targetAmount) {
    return 'Your ${Format.money(amount)} took it over the line. The target is reached.';
  }
  if (after > before) return 'Your ${Format.money(amount)} took it from $before% to $after%.';
  return 'Your ${Format.money(amount)} is part of the ${Format.money(campaign.collectedAmount + amount)} raised.';
}

// Rounded down: nothing reads as 100% until the target is really met.
int _percent(double raised, double target) => (raised / target * 100).floor();

/// A campaign's bar filling from where it was to where this payment took it, with the sentence under it.
class PaymentImpactCard extends StatelessWidget {
  const PaymentImpactCard({required this.campaign, required this.amount, super.key});

  final Campaign campaign;
  final double amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    double at(double raised, int paid) {
      if (campaign.isMembershipCampaign) {
        final of = campaign.totalEligibleMembers ?? 0;
        return of <= 0 ? 0 : (paid / of).clamp(0, 1);
      }
      return campaign.targetAmount <= 0 ? 0 : (raised / campaign.targetAmount).clamp(0, 1);
    }

    final from = at(campaign.collectedAmount, campaign.paidCount);
    final to = at(campaign.collectedAmount + amount, campaign.paidCount + 1);
    final still = MediaQuery.disableAnimationsOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Gap.lg),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(Corner.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (to > 0) ...[
            TweenAnimationBuilder<double>(
              tween: Tween(begin: still ? 1 : 0, end: 1),
              duration: const Duration(milliseconds: 1500),
              // Holds on the old figure for a moment, so the move is seen.
              curve: const Interval(0.35, 1, curve: Curves.easeInOutCubic),
              builder: (_, t, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: from + (to - from) * t,
                  minHeight: 12,
                  backgroundColor: primary.withValues(alpha: 0.15),
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
          ],
          Text(
            paymentImpact(campaign, amount) ?? '',
            style: theme.textTheme.titleSmall?.copyWith(color: primary),
          ),
        ],
      ),
    );
  }
}

/// The payment on paper: what for, how much, when, and the reference to quote.
class PaymentReceipt extends StatelessWidget {
  const PaymentReceipt({required this.title, required this.reference, this.amount, super.key});

  final String title;
  final String reference;
  final double? amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: Gap.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(width: Gap.lg),
          Expanded(
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: tabularFigures),
            ),
          ),
        ],
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Gap.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(Corner.card),
      ),
      child: Column(
        children: [
          if (amount != null)
            FitText(
              Format.money(amount!),
              alignment: Alignment.center,
              style: theme.textTheme.headlineMedium?.copyWith(fontFeatures: tabularFigures),
            ),
          const SizedBox(height: Gap.xs),
          Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleSmall),
          const SizedBox(height: Gap.md),
          const Divider(height: 1),
          row('Date', Format.date(DateTime.now())),
          row('Reference', reference),
        ],
      ),
    );
  }
}

/// One burst of paper in the community's colour, over whatever is beneath it. Plays once.
class Confetti extends StatelessWidget {
  const Confetti({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    final primary = Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 2600),
          builder: (_, t, _) => t == 1
              ? const SizedBox.shrink()
              : CustomPaint(size: Size.infinite, painter: _ConfettiPainter(t, primary)),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.primary);

  final double t;
  final Color primary;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final colors = [
      primary,
      Color.lerp(primary, Colors.white, 0.4)!,
      Color.lerp(primary, Colors.black, 0.3)!,
      const Color(0xFFE5A93C),
    ];
    final paint = Paint();
    final fade = t < 0.75 ? 1.0 : (1 - t) / 0.25;
    for (var i = 0; i < 110; i++) {
      final angle = -math.pi / 2 + (random.nextDouble() - 0.5) * 2.4;
      final speed = 0.45 + random.nextDouble() * 0.75;
      // Thrown up fast, slowed by the air, then falling.
      final travel = (1 - math.exp(-4 * t)) * speed * size.height * 0.55;
      final x = size.width / 2 + math.cos(angle) * travel * 0.85;
      final y = size.height * 0.3 + math.sin(angle) * travel + t * t * size.height * 0.75;
      final spin = random.nextDouble() * 6 + t * (6 + random.nextDouble() * 10);
      paint.color = colors[i % colors.length].withValues(alpha: fade);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(spin)
        ..scale(1, math.cos(spin * 1.3).abs().clamp(0.2, 1))
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: 9, height: 14),
            const Radius.circular(2),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t || old.primary != primary;
}
