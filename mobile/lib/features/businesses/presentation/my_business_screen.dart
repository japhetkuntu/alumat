import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/businesses/data/businesses_repository.dart';
import 'package:alumunion_app/features/businesses/domain/business_models.dart';
import 'package:alumunion_app/features/businesses/presentation/business_screen.dart';
import 'package:alumunion_app/features/businesses/presentation/business_widgets.dart';
import 'package:alumunion_app/features/businesses/presentation/businesses_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The member's own listing: where it stands, what the reviewer said, and what they can do with it.
class MyBusinessScreen extends ConsumerWidget {
  const MyBusinessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myBusinessProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Your business')),
      body: RefreshIndicator.adaptive(
        onRefresh: () async {
          ref.invalidate(myBusinessProvider);
          await ref.read(myBusinessProvider.future);
        },
        child: switch (mine) {
          AsyncValue(:final value, hasValue: true) when value == null => const _NoListing(),
          AsyncValue(:final value?) => _Listing(business: value),
          AsyncValue(:final error?) => ErrorState(
            error: error,
            title: "Your business couldn't load",
            onRetry: () => ref.invalidate(myBusinessProvider),
          ),
          _ => const SkeletonScope(
            label: 'Loading your business',
            child: Padding(
              padding: EdgeInsets.all(Gap.page),
              child: PanelList(children: [SkeletonRow(), SkeletonRow()]),
            ),
          ),
        },
      ),
    );
  }
}

class _NoListing extends StatelessWidget {
  const _NoListing();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Text('List your business', style: theme.textTheme.headlineSmall),
        const SizedBox(height: Gap.sm),
        Text(
          'Tell members what you do, where you are and how to reach you. An administrator checks it '
          'before it appears in the directory. You can list one business.',
          style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
        ),
        const SizedBox(height: Gap.xl),
        FilledButton(
          onPressed: () => context.push(Routes.businessForm),
          child: const Text('Start your listing'),
        ),
      ],
    );
  }
}

class _Listing extends ConsumerStatefulWidget {
  const _Listing({required this.business});

  final BusinessListing business;

  @override
  ConsumerState<_Listing> createState() => _ListingState();
}

class _ListingState extends ConsumerState<_Listing> {
  bool _busy = false;

  BusinessListing get b => widget.business;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      ref
        ..invalidate(myBusinessProvider)
        ..invalidate(businessListProvider);
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on Object catch (e, stack) {
      messenger.showSnackBar(SnackBar(content: Text(ApiException.messageFor(e, stack))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleHidden() {
    final hide = !b.isHiddenByMember;
    return _run(
      () => ref.read(businessesRepositoryProvider).setHidden(b.id, hidden: hide),
      hide ? 'Hidden from the directory.' : 'Back in the directory.',
    );
  }

  Future<void> _withdraw() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw your listing?'),
        content: const Text(
          "It won't be reviewed, and what you wrote is deleted. You can start a new one later.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (sure != true) return;
    await _run(() => ref.read(businessesRepositoryProvider).withdraw(b.id), 'Listing withdrawn.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = listingState(b);
    final notes = b.adminNotes?.trim() ?? '';
    final changes = b.pendingChanges;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Tag(state.label, tone: state.tone),
        ),
        const SizedBox(height: Gap.sm),
        Text(state.explanation, style: theme.textTheme.bodyMedium),
        if (b.isRejected && notes.isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('What the reviewer said', style: theme.textTheme.labelMedium),
                const SizedBox(height: Gap.xs),
                Text(notes, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
        if (b.hasPendingEdit && changes != null) ...[
          const SizedBox(height: Gap.lg),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your edit is waiting for review', style: theme.textTheme.titleSmall),
                const SizedBox(height: Gap.xs),
                Text(
                  'The listing below stays as it is until an administrator approves the change. '
                  'Sending another edit replaces this one.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                ),
                if ((changes.businessName ?? '').trim().isNotEmpty &&
                    changes.businessName!.trim() != b.businessName.trim()) ...[
                  const SizedBox(height: Gap.sm),
                  Text(
                    'New name: ${changes.businessName!.trim()}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: Gap.xl),
        if (!b.isTakenDown)
          OutlinedButton(
            onPressed: _busy ? null : () => context.push(Routes.businessForm, extra: b),
            child: Text(b.isApproved ? 'Edit listing' : 'Change listing'),
          ),
        if (b.isLive) ...[
          const SizedBox(height: Gap.sm),
          OutlinedButton(
            onPressed: () => context.push(Routes.business(b.id)),
            child: const Text('See it as members do'),
          ),
        ],
        if (b.isApproved || b.isTakenDown) ...[
          const SizedBox(height: Gap.sm),
          OutlinedButton(
            onPressed: _busy ? null : _toggleHidden,
            child: Text(b.isHiddenByMember ? 'Show in the directory' : 'Hide from the directory'),
          ),
        ],
        if (b.isPending) ...[
          const SizedBox(height: Gap.sm),
          TextButton(
            onPressed: _busy ? null : _withdraw,
            style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
            child: const Text('Withdraw listing'),
          ),
        ],
        const SizedBox(height: Gap.xl),
        Text(
          b.hasPendingEdit && b.isLive ? 'What members see now' : 'Your listing',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: Gap.md),
        Panel(child: BusinessDetails(business: b, showOwner: false)),
      ],
    );
  }
}
