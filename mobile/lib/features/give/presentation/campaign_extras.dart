import 'dart:async';

import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/give/data/give_repository.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Shares a fundraiser: its public page when the community published one, so anyone can give,
/// otherwise its page in the member portal.
class ShareFundraiserButton extends ConsumerWidget {
  const ShareFundraiserButton({required this.campaign, super.key});

  final Campaign campaign;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: 'Share',
    // Its own light disc, so it shows on top of any cover picture.
    style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.9)),
    icon: Icon(Icons.adaptive.share, color: AppColors.foreground, size: 20),
    onPressed: () => shareFundraiser(context, ref, campaign),
  );
}

/// Opens the share sheet with a link to [campaign], after [lead] when there is one.
Future<void> shareFundraiser(
  BuildContext context,
  WidgetRef ref,
  Campaign campaign, {
  String? lead,
}) async {
  final institution = ref.read(sessionControllerProvider).value?.current?.institution;
  if (institution == null) return;
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  final config = ref.read(appConfigProvider);
  final published = await ref.read(giveRepositoryProvider).hasPublicPage(campaign.id);
  final link = config.institutionWebUrl(
    institution.slug,
    published ? 'fundraiser/${campaign.id}' : 'contributions/${campaign.id}',
  );
  await SharePlus.instance.share(
    ShareParams(
      text: '${lead ?? campaign.title}\n$link',
      subject: campaign.title,
      sharePositionOrigin: origin,
    ),
  );
}

/// The givers who chose to be named. Names only, never amounts.
class Supporters extends ConsumerWidget {
  const Supporters({required this.campaignId, super.key});

  final String campaignId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(supportersProvider(campaignId)).value ?? const [];
    if (names.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    const most = 40;
    return Padding(
      padding: const EdgeInsets.only(top: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('With thanks to', style: theme.textTheme.titleMedium),
          const SizedBox(height: Gap.md),
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final name in names.take(most))
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(Corner.small),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
                    child: Text(name, style: theme.textTheme.bodyMedium),
                  ),
                ),
            ],
          ),
          if (names.length > most) ...[
            const SizedBox(height: Gap.sm),
            Text('and ${names.length - most} more', style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// The member's pledge to this fundraiser if they have one, or the way to make one.
class PledgeSection extends ConsumerWidget {
  const PledgeSection({required this.campaign, super.key});

  final Campaign campaign;

  Future<void> _cancel(BuildContext context, WidgetRef ref, Pledge pledge) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await askToConfirm(
      context,
      icon: Icons.volunteer_activism_rounded,
      title: 'Cancel your pledge?',
      message: "We'll stop reminding you about it. You can pledge again any time.",
      confirm: 'Cancel pledge',
      cancel: 'Keep it',
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(giveRepositoryProvider).cancelPledge(pledge.id);
      ref.invalidate(myPledgesProvider);
      messenger.showSnackBar(const SnackBar(content: ToastContent('Pledge cancelled')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: ToastContent.error(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pledges = ref.watch(myPledgesProvider).value;
    if (pledges == null) return const SizedBox.shrink();
    final open = pledges.where((p) => p.campaignId == campaign.id && p.isOpen).firstOrNull;
    final theme = Theme.of(context);
    if (open != null) {
      return Padding(
        padding: const EdgeInsets.only(top: Gap.xl),
        child: Panel(
          child: Row(
            children: [
              Icon(Icons.event_available_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'You pledged ${Format.money(open.amount)}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      open.paid > 0
                          ? '${Format.money(open.outstanding)} to go, by ${Format.date(open.dueDate)}'
                          : 'To give by ${Format.date(open.dueDate)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: () => _cancel(context, ref, open), child: const Text('Cancel')),
            ],
          ),
        ),
      );
    }
    if (!campaign.takesPledges) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: Gap.xl),
      child: OutlinedButton.icon(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          useRootNavigator: true,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (_) => _PledgeSheet(campaign: campaign),
        ),
        icon: const Icon(Icons.event_available_rounded),
        label: Text(campaign.pledgeOnly ? 'Make a pledge' : 'Pledge to give later'),
      ),
    );
  }
}

class _PledgeSheet extends ConsumerStatefulWidget {
  const _PledgeSheet({required this.campaign});

  final Campaign campaign;

  @override
  ConsumerState<_PledgeSheet> createState() => _PledgeSheetState();
}

class _PledgeSheetState extends ConsumerState<_PledgeSheet> {
  final _amount = TextEditingController();
  DateTime? _date;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 5, today.month, today.day),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final date = _date;
    if (amount <= 0) return setState(() => _error = 'Enter the amount you plan to give.');
    if (date == null) return setState(() => _error = 'Choose when you plan to give it.');
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(giveRepositoryProvider).pledge(widget.campaign.id, amount, date);
      ref.invalidate(myPledgesProvider);
      unawaited(HapticFeedback.mediumImpact());
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(
          content: ToastContent("Thank you. We'll remind you as your date gets close."),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final presets = [
      ('In a month', DateTime(today.year, today.month + 1, today.day)),
      ('In 3 months', DateTime(today.year, today.month + 3, today.day)),
      ('In 6 months', DateTime(today.year, today.month + 6, today.day)),
    ];
    final custom = _date != null && !presets.any((p) => p.$2 == _date);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Gap.page,
        0,
        Gap.page,
        Gap.lg + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Make a pledge', style: theme.textTheme.titleLarge),
            const SizedBox(height: Gap.xs),
            Text(
              'A promise to give later. Nothing is charged now, and you can cancel it.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: Gap.lg),
            TextField(
              controller: _amount,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: 'GH₵ ',
                fillColor: AppColors.muted,
              ),
            ),
            const SizedBox(height: Gap.lg),
            Text('When?', style: theme.textTheme.titleSmall),
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.sm,
              children: [
                for (final (label, date) in presets)
                  ChoiceChip(
                    backgroundColor: AppColors.muted,
                    label: Text(label),
                    selected: _date == date,
                    onSelected: _busy ? null : (_) => setState(() => _date = date),
                  ),
                ChoiceChip(
                  backgroundColor: AppColors.muted,
                  label: Text(custom ? Format.date(_date!) : 'Pick a date'),
                  selected: custom,
                  onSelected: _busy ? null : (_) => _pick(),
                ),
              ],
            ),
            if (_error != null) ...[const SizedBox(height: Gap.md), FormError(_error)],
            const SizedBox(height: Gap.lg),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : 'Make my pledge'),
            ),
          ],
        ),
      ),
    );
  }
}
