import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/text/unbreakable.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/auth_page.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/join/data/join_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Setting a new password from the link in a reset email. It changes this institution's account
/// only, as on the web.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({
    required this.slug,
    required this.email,
    required this.token,
    super.key,
  });

  final String slug;
  final String email;
  final String token;

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save(InstitutionSummary? institution) async {
    if (_password.text.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    if (_confirm.text != _password.text) {
      setState(() => _error = 'The passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(joinRepositoryProvider)
          .resetPassword(
            widget.slug,
            email: widget.email,
            token: widget.token,
            newPassword: _password.text,
          );
      if (!mounted) return;
      confirmHaptic();
      final messenger = ScaffoldMessenger.of(context);
      context.go(Routes.welcome);
      if (institution != null) unawaited(context.push(Routes.password, extra: institution));
      messenger.showSnackBar(
        const SnackBar(content: ToastContent('Password changed. Sign in with your new password.')),
      );
    } on Object catch (e, stack) {
      if (mounted) setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final institution = ref.watch(publicInstitutionProvider(widget.slug)).value;
    return Theme(
      data: buildAppTheme(primaryColorHex: institution?.primaryColorHex),
      child: AuthPage(
        icon: Icons.lock_reset_rounded,
        mark: institution == null ? null : InstitutionMark(institution: institution, size: 68),
        title: 'Set a new password',
        subtitle:
            'For ${unbreakable(widget.email)}'
            '${institution == null ? '' : ' at ${institution.name}'}.',
        error: _error,
        action: BusyButton(
          label: 'Save password',
          busy: _busy,
          onPressed: () => _save(institution),
        ),
        children: [
          AutofillGroup(
            child: Column(
              children: [
                TextField(
                  controller: _password,
                  obscureText: _hidden,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'New password',
                    suffixIcon: IconButton(
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _confirm,
                  obscureText: _hidden,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(institution),
                  decoration: const InputDecoration(labelText: 'Type it again'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.lg),
          PasswordChecks(password: _password, confirm: _confirm),
        ],
      ),
    );
  }
}
