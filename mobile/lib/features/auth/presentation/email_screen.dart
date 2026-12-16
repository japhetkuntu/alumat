import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/auth_page.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/features/auth/presentation/email_sign_in_flow.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class EmailScreen extends ConsumerStatefulWidget {
  const EmailScreen({super.key});

  @override
  ConsumerState<EmailScreen> createState() => _EmailScreenState();
}

class _EmailScreenState extends ConsumerState<EmailScreen> {
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Adding another community: start from the email this member already signs in with.
    final flowEmail = ref.read(emailSignInFlowProvider).email;
    _email.text = flowEmail.isNotEmpty
        ? flowEmail
        : ref.read(sessionControllerProvider).value?.current?.member.email ?? '';
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!email.contains('@') || email.length < 3) {
      setState(() => _error = 'Enter the email address you registered with.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(emailSignInFlowProvider.notifier).sendCode(email);
      if (mounted) await context.push(Routes.code);
    } on Object catch (e, stack) {
      setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthPage(
    icon: Icons.mail_outline_rounded,
    title: "What's your email?",
    subtitle:
        'Use the address your alumni association has for you. '
        "We'll email it a 6-digit code to sign in.",
    error: _error,
    action: BusyButton(label: 'Send code', busy: _busy, onPressed: _submit),
    children: [
      TextField(
        controller: _email,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.go,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        decoration: const InputDecoration(
          labelText: 'Email address',
          prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
        ),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: Gap.lg),
      Text(
        "If you belong to more than one community, you'll choose which one to open next.",
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}
