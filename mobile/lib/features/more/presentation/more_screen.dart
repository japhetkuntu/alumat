import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sessionControllerProvider).value;
    final current = state?.current;
    if (state == null || current == null) return const SizedBox.shrink();
    final sessions = ref.read(sessionControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          ListTile(
            leading: InstitutionMark(institution: current.institution),
            title: Text('${current.member.firstName} ${current.member.lastName}'.trim()),
            subtitle: Text('${current.member.email}\nSigned in to ${current.institution.name}'),
            isThreeLine: true,
          ),
          const Divider(),
          if (ref.watch(communitySettingsProvider).orDefault.has(Feature.news))
            ListTile(
              leading: const Icon(Icons.article_outlined),
              title: const Text('News'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.news),
            ),
          const Divider(),
          const _SectionLabel('Your communities'),
          for (final other in state.others)
            ListTile(
              leading: InstitutionMark(institution: other.institution, size: 32),
              title: Text(other.institution.name),
              trailing: const Text('Switch'),
              onTap: () async {
                await sessions.switchTo(other.institution.id);
                if (context.mounted) context.go(Routes.home);
              },
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Add another community'),
            subtitle: const Text('Sign in with an email code'),
            onTap: () => context.push(Routes.email),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.destructive),
            title: Text(
              'Sign out of ${current.institution.name}',
              style: const TextStyle(color: AppColors.destructive),
            ),
            onTap: () =>
                _confirmSignOut(context, current.institution.name, sessions.signOutCurrent),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    String name,
    Future<void> Function() signOut,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Sign out of $name?'),
        content: const Text('Your other communities stay signed in.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok ?? false) await signOut();
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppColors.mutedForeground),
    ),
  );
}
