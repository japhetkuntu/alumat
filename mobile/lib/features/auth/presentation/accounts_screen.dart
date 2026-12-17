import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/text/unbreakable.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/auth_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/features/auth/domain/sign_in_models.dart';
import 'package:alumunion_app/features/auth/presentation/email_sign_in_flow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shown when the verified email has no account, or more than one. Each row is a separate account.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  String? _busyId;
  String? _error;

  Future<void> _choose(SignInAccount account) async {
    setState(() {
      _busyId = account.institutionId;
      _error = null;
    });
    try {
      final choice = await ref.read(emailSignInFlowProvider.notifier).choose(account);
      if (!mounted) return;
      switch (choice) {
        case AwaitingApproval(:final institution):
          context.go(Routes.pending, extra: institution);
        case SignedIn():
          context.go(Routes.home);
      }
    } on Object catch (e, stack) {
      setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(emailSignInFlowProvider.select((s) => s.verified?.accounts)) ?? [];
    final email = ref.watch(emailSignInFlowProvider.select((s) => s.email));

    if (accounts.isEmpty) {
      return AuthPage(
        icon: Icons.person_search_outlined,
        title: 'No community found',
        subtitle: email.endsWith('@privaterelay.appleid.com')
            ? "Apple hid your email, so we can't match it to your membership. Go back and use "
                  'the email your community knows you by, with an email code.'
            : "${unbreakable(email)} isn't linked to any community. You may have registered with "
                  'a different email. If you are new, find your community and sign up.',
        action: FilledButton(
          onPressed: () => context.go(Routes.welcome),
          child: const Text('Try another email'),
        ),
      );
    }

    final theme = Theme.of(context);
    return AuthPage(
      icon: Icons.groups_outlined,
      title: 'Choose a community',
      subtitle:
          '${unbreakable(email)} has an account in each of these. Pick one to open now; '
          'you can add the others later from More.',
      error: _error,
      children: [
        for (final account in accounts) ...[
          Panel(
            onTap: _busyId == null ? () => _choose(account) : null,
            child: Row(
              children: [
                InstitutionMark(institution: account.institution, size: 48),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account.name, style: theme.textTheme.titleMedium),
                      if (account.status == AccountStatus.pending)
                        Text('Waiting for approval', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: Gap.sm),
                if (_busyId == account.institutionId)
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  const Icon(Icons.chevron_right, color: AppColors.mutedForeground),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
        ],
      ],
    );
  }
}
