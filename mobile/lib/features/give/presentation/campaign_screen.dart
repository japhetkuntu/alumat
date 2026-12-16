import 'dart:async';

import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/photo_header.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/video_cards.dart';
import 'package:alumunion_app/features/give/data/give_repository.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/give/presentation/campaign_extras.dart';
import 'package:alumunion_app/features/give/presentation/campaign_tile.dart';
import 'package:alumunion_app/features/give/presentation/checkout.dart';
import 'package:alumunion_app/features/give/presentation/give_providers.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class CampaignScreen extends ConsumerWidget {
  const CampaignScreen({required this.campaignId, super.key});

  final String campaignId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(campaignDetailProvider(campaignId))) {
        AsyncValue(:final value?) => _CampaignView(campaign: value),
        AsyncValue(:final error?) => Scaffold(
          appBar: AppBar(),
          body: ErrorState(
            error: error,
            title: "This couldn't load",
            onRetry: () => ref.invalidate(campaignDetailProvider(campaignId)),
          ),
        ),
        _ => Scaffold(
          appBar: AppBar(),
          body: const Padding(
            padding: EdgeInsets.all(Gap.page),
            child: SkeletonScope(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(width: 120, height: 12),
                  SizedBox(height: Gap.md),
                  Skeleton(width: 280, height: 26),
                  SizedBox(height: Gap.xl),
                  Skeleton(height: 4),
                  SizedBox(height: Gap.sm),
                  Skeleton(width: 200),
                ],
              ),
            ),
          ),
        ),
      };
}

class _CampaignView extends ConsumerStatefulWidget {
  const _CampaignView({required this.campaign});

  final Campaign campaign;

  @override
  ConsumerState<_CampaignView> createState() => _CampaignViewState();
}

class _CampaignViewState extends ConsumerState<_CampaignView> {
  final _custom = TextEditingController();
  double? _chosen;
  bool _busy = false;

  Campaign get c => widget.campaign;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  List<Widget> get _actions => [
    if (!c.isMembershipCampaign)
      Padding(
        padding: const EdgeInsets.only(right: Gap.sm),
        child: ShareFundraiserButton(campaign: c),
      ),
  ];

  /// The member's pledge here that is still being paid off.
  Pledge? get _openPledge => c.pledgersOnly
      ? ref
            .watch(myPledgesProvider)
            .value
            ?.where((p) => p.campaignId == c.id && p.isOpen)
            .firstOrNull
      : null;

  /// Someone paying off a pledge starts with what is still to come.
  double _suggested(bool pensioner) =>
      _openPledge?.outstanding ?? c.amountFor(pensioner: pensioner);

  /// What the Pay button pays: dues are fixed; a fundraiser takes the chosen or typed amount, else the suggestion.
  double _payAmount(bool pensioner) {
    if (c.isMembershipCampaign) return _suggested(pensioner);
    final typed = double.tryParse(_custom.text.trim());
    if (typed != null && typed > 0) return typed;
    return _chosen ?? _suggested(pensioner);
  }

  Future<void> _pay(double amount) async {
    setState(() => _busy = true);
    final repo = ref.read(giveRepositoryProvider);
    final outcome = await runCheckout(
      context,
      ref,
      returnPath: 'contributions/callback',
      start: (callbackUrl) => repo.startPayment(c, amount, callbackUrl),
      status: repo.paymentStatus,
      title: c.title,
      amount: amount,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome != null) refreshAfterPayment(ref);
    if (outcome == PaymentOutcome.successful) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pensioner = ref.watch(myProfileProvider).value?.isPensioner ?? false;
    final latest = ref.watch(latestPaymentByCampaignProvider)[c.id];
    final paidIds = ref.watch(contributionSummaryProvider).value?.paidCampaignIds ?? const [];
    final duesPaid =
        c.isMembershipCampaign && (paidIds.contains(c.id) || (latest?.isSuccessful ?? false));
    final suggested = _suggested(pensioner);
    final memberChooses = !c.isMembershipCampaign && suggested <= 0;
    final amount = _payAmount(pensioner);
    final openPledge = _openPledge;
    final checkingPledge = c.pledgersOnly && ref.watch(myPledgesProvider).isLoading;
    final canGive = c.isOpen && (c.openToAll || openPledge != null);
    final closedNote = canGive
        ? null
        : !c.isOpen
        ? (c.isMembershipCampaign
              ? 'These dues are no longer being collected.'
              : 'This fundraiser has closed. Thank you to everyone who took part.')
        : c.ended
        ? "This fundraiser's deadline has passed, so it is no longer taking payments."
        : checkingPledge
        ? 'Checking your pledge…'
        : c.takesPledges
        ? 'This fundraiser takes pledges first. Make a pledge, then you can pay it off here.'
        : 'The deadline has passed. Only members paying off a pledge they made before it can still give.';

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          if (c.bannerImageUrl == null)
            SliverAppBar(pinned: true, actions: _actions)
          else
            SliverAppBar(
              pinned: true,
              actions: _actions,
              expandedHeight: 200,
              backgroundColor: AppColors.background,
              leading: const PhotoBackButton(),
              flexibleSpace: FlexibleSpaceBar(
                background: Semantics(
                  button: true,
                  label: 'See the picture',
                  child: GestureDetector(
                    onTap: () {
                      final photos = [
                        ...{c.bannerImageUrl!, ...htmlImageUrls(c.description ?? '')},
                      ];
                      unawaited(
                        openGallery(context, [
                          for (final u in photos) GalleryPhoto(u),
                        ], title: c.title),
                      );
                    },
                    child: CachedNetworkImage(
                      imageUrl: c.bannerImageUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                      errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
                    ),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.xxl),
            sliver: SliverList.list(
              children: [
                Text(
                  [
                    if (c.isMembershipCampaign) 'Membership dues' else 'Fundraiser',
                    ?c.communityName,
                  ].join(' · '),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: Gap.xs),
                Text(c.title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: Gap.xl),
                if (!c.openEnded) ...[ProgressLine(c.progress), const SizedBox(height: Gap.sm)],
                Text(
                  campaignProgressText(c),
                  style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: tabularFigures),
                ),
                const SizedBox(height: 2),
                Text('Due ${Format.date(c.deadline)}', style: theme.textTheme.bodySmall),
                if (!c.isMembershipCampaign && canGive) ...[
                  const SizedBox(height: Gap.xl),
                  Text(
                    openPledge != null
                        ? 'Pay off your pledge'
                        : memberChooses
                        ? 'How much would you like to give?'
                        : 'Amount',
                    style: theme.textTheme.titleMedium,
                  ),
                  if (!memberChooses) ...[
                    const SizedBox(height: 2),
                    Text(
                      openPledge != null
                          ? '${Format.money(suggested)} still to go. Pay it all now or just a part.'
                          : 'Suggested: ${Format.moneyWhole(suggested)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: Gap.md),
                  if (!memberChooses && openPledge == null)
                    Row(
                      spacing: Gap.sm,
                      children: [
                        for (final mult in const [1.0, 1.5, 2.0, 3.0])
                          Expanded(
                            child: _AmountChip(
                              amount: (suggested * mult).roundToDouble(),
                              selected:
                                  _custom.text.isEmpty &&
                                  amount == (suggested * mult).roundToDouble(),
                              onTap: () => setState(() {
                                _custom.clear();
                                _chosen = (suggested * mult).roundToDouble();
                              }),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: Gap.md),
                  TextField(
                    controller: _custom,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: memberChooses ? 'Amount' : 'Or enter your own amount',
                      prefixText: 'GH₵ ',
                    ),
                  ),
                ],
                if (!c.isMembershipCampaign && (c.allowPledges || c.pledgeOnly || c.pledgersOnly))
                  PledgeSection(campaign: c),
                if ((c.description ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  Text('About', style: theme.textTheme.titleMedium),
                  const SizedBox(height: Gap.sm),
                  HtmlBody(c.description!, photosBefore: [?c.bannerImageUrl], title: c.title),
                ],
                if ((c.youtubeVideoUrl ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  Text('Video', style: theme.textTheme.titleMedium),
                  const SizedBox(height: Gap.sm),
                  VideoCards(urls: [c.youtubeVideoUrl!], title: c.title),
                ],
                if (!c.isMembershipCampaign) Supporters(campaignId: c.id),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _PayBar(
        campaign: c,
        amount: amount,
        pensioner: pensioner,
        duesPaid: duesPaid,
        closedNote: closedNote,
        pending: latest?.isPending ?? false,
        busy: _busy,
        onPay: amount > 0 ? () => _pay(amount) : null,
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({required this.amount, required this.selected, required this.onTap});

  final double amount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? primary.withValues(alpha: 0.08) : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corner.control),
          side: BorderSide(color: selected ? primary : AppColors.border, width: 1.5),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              Format.moneyWhole(amount),
              textAlign: TextAlign.center,
              maxLines: 1,
              style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
            ),
          ),
        ),
      ),
    );
  }
}

class _PayBar extends StatelessWidget {
  const _PayBar({
    required this.campaign,
    required this.amount,
    required this.pensioner,
    required this.duesPaid,
    required this.closedNote,
    required this.pending,
    required this.busy,
    required this.onPay,
  });

  final Campaign campaign;
  final double amount;
  final bool pensioner;
  final bool duesPaid;

  /// Why there is nothing to pay here, when there isn't.
  final String? closedNote;
  final bool pending;
  final bool busy;
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Widget content;
    if (duesPaid) {
      content = Row(
        children: [
          const Icon(Icons.check_circle, color: AppColors.success),
          const SizedBox(width: Gap.sm),
          Text('Your dues are paid', style: theme.textTheme.titleSmall),
        ],
      );
    } else if (closedNote != null) {
      content = Text(
        closedNote!,
        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
        textAlign: TextAlign.center,
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pending)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Text(
                'Your last payment here is still being confirmed. Check your history before paying again.',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          FilledButton(
            onPressed: busy ? null : onPay,
            child: busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                  )
                : Text(amount > 0 ? 'Pay ${Format.money(amount)}' : 'Enter an amount'),
          ),
          if (campaign.isMembershipCampaign &&
              pensioner &&
              campaign.pensionerAmountPerMember != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Pensioner rate',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      );
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: const EdgeInsets.all(Gap.page - 4), child: content),
      ),
    );
  }
}
