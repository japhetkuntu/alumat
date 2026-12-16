import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/introduce_button.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// People the member may know, as photo cards to swipe through.
class SuggestionCards extends StatelessWidget {
  const SuggestionCards({required this.suggestions, super.key});

  final List<DirectorySuggestion> suggestions;

  static const _width = 216.0;

  @override
  Widget build(BuildContext context) {
    // Room for the words to grow with the member's text size.
    final extra = (MediaQuery.textScalerOf(context).scale(100) - 100).clamp(0, 150);
    return SizedBox(
      height: 292 + extra.toDouble(),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const SizedBox(width: Gap.md),
        itemBuilder: (_, i) => SizedBox(width: _width, child: _SuggestionCard(suggestions[i])),
      ),
    );
  }
}

class _SuggestionCard extends ConsumerWidget {
  const _SuggestionCard(this.suggestion);

  final DirectorySuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final m = suggestion.member;
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final year = settings.hasGraduationYears && m.graduationYear > 0
        ? settings.yearLabel(m.graduationYear)
        : null;
    final detail = m.role ?? year;
    final reason = suggestion.reasons.firstOrNull;
    final url = m.profilePictureUrl ?? '';
    final primary = theme.colorScheme.primary;
    final noPhoto = ColoredBox(
      color: Color.lerp(primary, Colors.white, 0.25)!,
      child: Align(
        alignment: const Alignment(0, -0.55),
        child: Text(
          PersonAvatar.initials(m.fullName),
          textScaler: TextScaler.noScaling,
          style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w600, color: Colors.white),
        ),
      ),
    );

    return Material(
      color: primary,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url.isEmpty)
            noPhoto
          else
            CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
              errorWidget: (_, _, _) => noPhoto,
            ),
          // Dark enough under the words that white text reads on any photo.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0x99000000), Color(0xE6000000)],
                stops: [0.3, 0.6, 1],
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: () => context.push(Routes.member, extra: m)),
          ),
          Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Taps on the words fall through to the card itself.
                IgnorePointer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.fullName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
                      ),
                      if (detail != null)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
                        ),
                      if (reason != null) ...[
                        const SizedBox(height: Gap.xs),
                        Row(
                          children: [
                            const Icon(Icons.groups_rounded, size: 16, color: Colors.white),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                reason,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (settings.has(Feature.introductions)) _ConnectButton(m),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectButton extends ConsumerWidget {
  const _ConnectButton(this.member);

  final DirectoryMember member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(introStateProvider(member.id)).value;
    if (state == null) return const SizedBox(height: Gap.sm + 44);
    void profile() => context.push(Routes.member, extra: member);
    final id = state.introductionId;
    void chat() => id == null ? profile() : context.push(Routes.conversation(id));

    final action = switch (state.state) {
      IntroStateKind.self || IntroStateKind.unavailable => null,
      IntroStateKind.connected => (Icons.chat_bubble_outline, 'Message', chat),
      IntroStateKind.incoming => (Icons.reply_rounded, 'Reply', chat),
      IntroStateKind.pending => (Icons.check_rounded, 'Requested', profile),
      // Resuming and unblocking need explaining first, which the profile does.
      IntroStateKind.resumable ||
      IntroStateKind.blocked => (Icons.person_outline, 'View profile', profile),
      _ => (
        Icons.person_add_alt_1_rounded,
        'Connect',
        () => showIntroduceSheet(
          context,
          memberId: member.id,
          person: IntroPerson(
            id: member.id,
            name: member.fullName,
            photoUrl: member.profilePictureUrl,
            headline: member.role,
          ),
          reconnect: state.state == IntroStateKind.reconnectable,
        ),
      ),
    };
    if (action == null) return const SizedBox.shrink();
    final (icon, label, onPressed) = action;
    return Padding(
      padding: const EdgeInsets.only(top: Gap.sm),
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.foreground,
          minimumSize: const Size.fromHeight(44),
          padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
