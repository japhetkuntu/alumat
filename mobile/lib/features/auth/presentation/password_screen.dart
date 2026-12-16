import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/auth_page.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/features/auth/data/auth_repository.dart';
import 'package:alumunion_app/features/join/data/join_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Password sign-in to one institution's account. The password is that account's own.
class PasswordScreen extends ConsumerStatefulWidget {
  const PasswordScreen({required this.institution, super.key});

  final InstitutionSummary institution;

  @override
  ConsumerState<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends ConsumerState<PasswordScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await ref
          .read(authRepositoryProvider)
          .signInWithPassword(widget.institution, _email.text.trim(), _password.text);
      await ref.read(sessionControllerProvider.notifier).signedIn(session);
      if (mounted) context.go(Routes.home);
    } on Object catch (e, stack) {
      if (mounted) setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Two ways back in: a reset link for this account, or an email code, which proves the mailbox
  /// just as the link would and needs no new password.
  Future<void> _forgot() async {
    final choice = await showModalBottomSheet<_Forgot>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: Text('Forgot your password?', style: Theme.of(context).textTheme.titleLarge),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              leading: const Icon(Icons.pin_outlined),
              title: const Text('Sign in with an email code'),
              subtitle: const Text('Quickest. No new password needed.'),
              onTap: () => Navigator.pop(context, _Forgot.code),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              leading: const Icon(Icons.lock_reset_outlined),
              title: const Text('Email me a reset link'),
              subtitle: Text('To set a new password for ${widget.institution.name}'),
              onTap: () => Navigator.pop(context, _Forgot.link),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == _Forgot.code) {
      await context.push(Routes.email);
      return;
    }
    final email = _email.text.trim().toLowerCase();
    if (email.isEmpty) {
      setState(() => _error = 'Enter your email address, then choose the reset link again.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(joinRepositoryProvider).forgotPassword(widget.institution.slug, email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'If $email has an account here, we have sent it a link to set a new password.',
          ),
        ),
      );
    } on Object catch (e, stack) {
      if (mounted) setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    // In the community's own colour, as its sign-up is.
    data: buildAppTheme(primaryColorHex: widget.institution.primaryColorHex),
    child: AuthPage(
      mark: InstitutionMark(institution: widget.institution, size: 68),
      title: 'Sign in to ${widget.institution.name}',
      error: _error,
      action: BusyButton(label: 'Sign in', busy: _busy, onPressed: _submit),
      children: [
        AutofillGroup(
          child: Column(
            children: [
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const [AutofillHints.email, AutofillHints.username],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _password,
                obscureText: _hidden,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                  suffixIcon: IconButton(
                    tooltip: _hidden ? 'Show password' : 'Hide password',
                    icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.sm),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: _forgot, child: const Text('Forgot password?')),
        ),
      ],
    ),
  );
}

enum _Forgot { code, link }
