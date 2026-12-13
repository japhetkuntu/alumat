import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/text/unbreakable.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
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
      return FormPage(
        title: 'No community found',
        subtitle:
            "${unbreakable(email)} isn't linked to any community. You may have registered with a "
            'different email. If you are new, use the sign-up link your institution shared.',
        children: [
          OutlinedButton(
            onPressed: () => context.go(Routes.welcome),
            child: const Text('Try another email'),
          ),
        ],
      );
    }

    return FormPage(
      title: 'Choose a community',
      subtitle:
          '${unbreakable(email)} has an account in each of these. Pick one to open now; '
          'you can add the others later from More.',
      children: [
        FormError(_error),
        for (final account in accounts) ...[
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: InstitutionMark(institution: account.institution),
              title: Text(account.name),
              subtitle: account.status == AccountStatus.pending
                  ? const Text(
                      'Waiting for approval',
                      style: TextStyle(color: AppColors.mutedForeground),
                    )
                  : null,
              trailing: _busyId == account.institutionId
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: _busyId == null ? () => _choose(account) : null,
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
