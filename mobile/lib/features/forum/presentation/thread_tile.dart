import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/forum/domain/forum_models.dart';
import 'package:material_ui/material_ui.dart';

/// One thread in a list: who started it, what it is about, and whether it needs a reply.
class ThreadTile extends StatelessWidget {
  const ThreadTile({
    required this.thread,
    required this.onTap,
    this.showCommunity = true,
    super.key,
  });

  final ForumThread thread;
  final VoidCallback onTap;

  /// Off inside a group's own page, where naming the group on every thread says nothing new.
  final bool showCommunity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = thread;
    final tags = [
      if (t.isPinned) const Tag('Pinned', tone: TagTone.warning),
      if (t.categoryName != null && t.categoryName!.isNotEmpty) Tag(t.categoryName!),
      if (showCommunity && t.communityName != null && t.communityName!.isNotEmpty)
        Tag(t.communityName!, tone: TagTone.brand),
      if (t.isClosed) const Tag('Closed'),
    ];
    final activity = t.replyCount > 0
        ? Text(
            [
              t.repliesLabel,
              if (t.lastReplyByName != null && t.lastActivityAt != null)
                'latest from ${t.lastReplyByName} ${Format.ago(t.lastActivityAt!)}',
            ].join(', '),
            style: theme.textTheme.bodySmall,
          )
        : t.isClosed
        ? null
        : Text(
            'Be the first to reply',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PersonAvatar(name: t.author, photoUrl: t.authorProfilePictureUrl, size: 40),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tags.isNotEmpty) ...[
                    Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: tags),
                    const SizedBox(height: Gap.xs),
                  ],
                  Text(t.title, style: theme.textTheme.titleSmall),
                  if (t.excerpt != null && t.excerpt!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      t.excerpt!.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                    ),
                  ],
                  const SizedBox(height: Gap.xs),
                  Text(
                    '${t.author} · ${Format.ago(t.createdAt)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (activity != null) ...[const SizedBox(height: 2), activity],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
