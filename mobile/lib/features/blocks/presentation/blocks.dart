import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/blocks/data/blocks_repository.dart';
import 'package:alumunion_app/features/blocks/domain/blocked_member.dart';
import 'package:alumunion_app/features/forum/presentation/forum_providers.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'blocks.g.dart';

@riverpod
Future<List<BlockedMember>> blockedMembers(Ref ref) => ref.watch(blocksRepositoryProvider).list();

/// Everything that shows what other members wrote, so a block or unblock shows at once.
void _refreshAfterBlockChange(WidgetRef ref) => ref
  ..invalidate(blockedMembersProvider)
  ..invalidate(threadListProvider)
  ..invalidate(threadPostsProvider)
  ..invalidate(forumThreadProvider)
  ..invalidate(homeFeedProvider);

/// Asks first, then blocks. True when the member went ahead and the block was saved.
Future<bool> confirmAndBlock(
  BuildContext context,
  WidgetRef ref, {
  required String memberId,
  required String name,
}) async {
  final first = name.split(' ').first;
  final sure = await askToConfirm(
    context,
    icon: Icons.block_rounded,
    title: 'Block $name?',
    message:
        "You won't see each other's forum threads or replies, and neither of you can start an introduction. $first isn't told. You can unblock them in Settings.",
    confirm: 'Block',
    destructive: true,
  );
  if (!sure || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(blocksRepositoryProvider).block(memberId);
    _refreshAfterBlockChange(ref);
    messenger.showSnackBar(SnackBar(content: ToastContent('$name is blocked.')));
    return true;
  } on Object catch (e, stack) {
    messenger.showSnackBar(
      SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
    );
    return false;
  }
}

class BlockedMembersScreen extends ConsumerWidget {
  const BlockedMembersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedMembersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked members')),
      body: switch (blocked) {
        AsyncValue(:final error?) => ErrorState(
          error: error,
          onRetry: () => ref.invalidate(blockedMembersProvider),
          title: "Your blocked members couldn't load",
        ),
        AsyncValue(value: final list?) when list.isEmpty => const EmptyState(
          scene: Scene.blocked,
          title: "You haven't blocked anyone",
          message: 'To block someone, open their thread or reply in the forum and choose Block from its menu.',
        ),
        AsyncValue(value: final list?) => ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
          children: [
            Text(
              "You and these members don't see each other's forum posts, and can't start an introduction.",
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: Gap.md),
            PanelList(children: [for (final m in list) _BlockedRow(member: m)]),
          ],
        ),
        _ => const Padding(
          padding: EdgeInsets.all(Gap.page),
          child: LoadingState(Loading.blocked, count: 2),
        ),
      },
    );
  }
}

class _BlockedRow extends ConsumerStatefulWidget {
  const _BlockedRow({required this.member});

  final BlockedMember member;

  @override
  ConsumerState<_BlockedRow> createState() => _BlockedRowState();
}

class _BlockedRowState extends ConsumerState<_BlockedRow> {
  bool _busy = false;

  Future<void> _unblock() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(blocksRepositoryProvider).unblock(widget.member.id);
      _refreshAfterBlockChange(ref);
      messenger.showSnackBar(
        SnackBar(content: ToastContent('${widget.member.name} is unblocked.')),
      );
    } on Object catch (e, stack) {
      messenger.showSnackBar(
        SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
      );
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final settings = ref.watch(communitySettingsProvider).orDefault;
    return ListTile(
      leading: PersonAvatar(name: m.name, photoUrl: m.photoUrl, size: 40),
      title: Text(m.name),
      subtitle: settings.hasGraduationYears && (m.graduationYear ?? 0) > 0
          ? Text(settings.yearLabel(m.graduationYear!))
          : null,
      trailing: OutlinedButton(
        onPressed: _busy ? null : _unblock,
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
        child: const Text('Unblock'),
      ),
    );
  }
}
