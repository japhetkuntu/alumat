import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/text/unbreakable.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/auth_page.dart';
import 'package:alumunion_app/core/widgets/code_field.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/features/auth/domain/sign_in_models.dart';
import 'package:alumunion_app/features/auth/presentation/email_sign_in_flow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class CodeScreen extends ConsumerStatefulWidget {
  const CodeScreen({super.key});

  @override
  ConsumerState<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<CodeScreen> {
  static const _resendAfter = 60;

  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _notice;
  int _wait = _resendAfter;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
    _code.addListener(() {
      if (_error != null && _code.text.isNotEmpty) setState(() => _error = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _wait = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_wait <= 1) t.cancel();
      setState(() => _wait--);
    });
  }

  Future<void> _verify() async {
    if (_code.text.trim().length != 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final choice = await ref.read(emailSignInFlowProvider.notifier).verify(_code.text);
      if (!mounted) return;
      switch (choice) {
        case null:
          await context.push(Routes.accounts);
        case AwaitingApproval(:final institution):
          context.go(Routes.pending, extra: institution);
        case SignedIn():
          context.go(Routes.home);
      }
    } on Object catch (e, stack) {
      setState(() => _error = ApiException.messageFor(e, stack));
      _code.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _error = null;
      _notice = null;
    });
    try {
      await ref.read(emailSignInFlowProvider.notifier).resendCode();
      setState(() => _notice = 'We sent a new code.');
      _startCountdown();
    } on Object catch (e, stack) {
      setState(() => _error = ApiException.messageFor(e, stack));
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(emailSignInFlowProvider.select((s) => s.email));
    return AuthPage(
      icon: Icons.mark_email_unread_outlined,
      title: 'Check your email',
      subtitle:
          'Enter the 6-digit code we sent to ${unbreakable(email)}. It expires in 10 minutes. '
          "If it isn't in your inbox, look in spam.",
      error: _error,
      footer: [
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.md),
            child: Text(_notice!, textAlign: TextAlign.center),
          ),
      ],
      action: BusyButton(label: 'Continue', busy: _busy, onPressed: _verify),
      children: [
        CodeField(
          controller: _code,
          hasError: _error != null,
          onCompleted: (_) => unawaited(_verify()),
        ),
        const SizedBox(height: Gap.lg),
        TextButton(
          onPressed: _wait > 0 ? null : _resend,
          child: Text(_wait > 0 ? 'Send a new code in ${_wait}s' : 'Send a new code'),
        ),
        TextButton(onPressed: () => context.pop(), child: const Text('Use a different email')),
      ],
    );
  }
}
