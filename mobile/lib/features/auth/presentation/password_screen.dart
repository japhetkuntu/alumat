import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/features/auth/data/auth_repository.dart';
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

  @override
  Widget build(BuildContext context) => FormPage(
    leading: Align(
      alignment: Alignment.centerLeft,
      child: InstitutionMark(institution: widget.institution, size: 56),
    ),
    title: 'Sign in to ${widget.institution.name}',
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
              decoration: const InputDecoration(labelText: 'Email address'),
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
      const SizedBox(height: 20),
      FormError(_error),
      BusyButton(label: 'Sign in', busy: _busy, onPressed: _submit),
      const SizedBox(height: 12),
      TextButton(
        // Forgotten password: an email code proves the mailbox just as a reset link would.
        onPressed: () => context.push(Routes.email),
        child: const Text('Forgot password? Sign in with an email code'),
      ),
    ],
  );
}
