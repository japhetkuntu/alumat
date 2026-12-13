import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/features/join/join_links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The first screen when signed out. Platform-branded: nothing here names any institution unless
/// this phone was signed in to it before.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final last = ref.watch(sessionControllerProvider).value?.lastInstitution;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('AlumUnion', style: theme.textTheme.titleLarge),
              const Spacer(),
              Text('Sign in to your community', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 12),
              Text(
                'Use the email address you registered with. '
                "We'll send you a code, no password needed.",
                style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
              ),
              const Spacer(),
              if (last != null) ...[
                Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: InstitutionMark(institution: last),
                    title: Text(last.name),
                    subtitle: const Text('Sign in with your password'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(Routes.password, extra: last),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              FilledButton(
                onPressed: () => context.push(Routes.email),
                child: Text(last == null ? 'Continue with email' : 'Use an email code instead'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _showJoinHelp(context),
                child: const Text('Join a community'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Joining without a link is still being decided (plan, section 2.1). Until then a member joins
  // through their institution's sign-up link: opening it brings them here once universal links are
  // live, and meanwhile it can be pasted in.
  void _showJoinHelp(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _JoinSheet(onOpen: (location) => context.push(location)),
  );
}

class _JoinSheet extends ConsumerStatefulWidget {
  const _JoinSheet({required this.onOpen});

  final void Function(String location) onOpen;

  @override
  ConsumerState<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends ConsumerState<_JoinSheet> {
  final _link = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _open() {
    final location = appLocationForText(_link.text, ref.read(appConfigProvider));
    if (location == null || !location.startsWith('/join/')) {
      setState(
        () =>
            _error = "That isn't a sign-up link we know. Copy the whole link from your community.",
      );
      return;
    }
    Navigator.pop(context);
    widget.onOpen(location);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Joining a community', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text(
              'Use the sign-up link your community shared with you, in an email, a message, on '
              'its website or at an event. Open it on this phone, or copy it and paste it here.',
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _open(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: 'Sign-up link',
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _open, child: const Text('Continue')),
          ],
        ),
      ),
    ),
  );
}
