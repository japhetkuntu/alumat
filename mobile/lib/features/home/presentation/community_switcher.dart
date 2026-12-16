import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The community the member is in, as the Home header. Tapping it lists their other
/// communities, so switching is one tap from the first screen.
class CommunitySwitcherButton extends ConsumerWidget {
  const CommunitySwitcherButton({required this.institution, this.color, super.key});

  /// The text colour, when the button sits on the community's own colour.
  final Color? color;

  final InstitutionSummary institution;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '${institution.name}. Switch community',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => showCommunitySwitcher(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (color == null)
                InstitutionMark(institution: institution, size: 30)
              else
                // A light rim, or a mark in the community's colour would vanish into the header.
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: color!.withValues(alpha: 0.55), width: 1.5),
                    borderRadius: BorderRadius.circular(Corner.small + 2),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(1.5),
                    child: InstitutionMark(institution: institution, size: 30),
                  ),
                ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  institution.name,
                  style: theme.textTheme.titleMedium?.copyWith(color: color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.expand_more, size: 20, color: color ?? AppColors.mutedForeground),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showCommunitySwitcher(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true, // over the tab bar too
  showDragHandle: true,
  builder: (_) => const _SwitcherSheet(),
);

class _SwitcherSheet extends ConsumerWidget {
  const _SwitcherSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sessionControllerProvider).value;
    final current = state?.current;
    if (state == null || current == null) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
            child: Text('Your communities', style: theme.textTheme.titleMedium),
          ),
          for (final s in state.sessions)
            ListTile(
              leading: InstitutionMark(institution: s.institution, size: 36),
              title: Text(s.institution.name),
              trailing: s == current ? Icon(Icons.check, color: theme.colorScheme.primary) : null,
              selected: s == current,
              onTap: () async {
                Navigator.pop(context);
                if (s == current) return;
                await ref.read(sessionControllerProvider.notifier).switchTo(s.institution.id);
                confirmHaptic();
                if (context.mounted) context.go(Routes.home);
              },
            ),
          const Divider(),
          ListTile(
            leading: const SizedBox.square(dimension: 36, child: Icon(Icons.add)),
            title: const Text('Add another community'),
            subtitle: const Text('Sign in with an email code'),
            onTap: () {
              Navigator.pop(context);
              unawaited(context.push(Routes.email));
            },
          ),
          const SizedBox(height: Gap.sm),
        ],
      ),
    );
  }
}
