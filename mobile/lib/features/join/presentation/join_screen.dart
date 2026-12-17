import 'dart:async';

import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/text/unbreakable.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/auth_page.dart';
import 'package:alumunion_app/core/widgets/code_field.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/pick_field.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:alumunion_app/features/auth/presentation/social_button.dart';
import 'package:alumunion_app/features/join/data/join_repository.dart';
import 'package:alumunion_app/features/join/domain/join_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Signing up to one institution from its sign-up link. The steps match the web: about you,
/// membership details (left out where a community asks none), a password, then the emailed code.
class JoinScreen extends ConsumerWidget {
  const JoinScreen({required this.link, super.key});

  final SignUpLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(signUpFormProvider(link.slug, link.onboardingToken));
    return switch (form) {
      // Branded as the institution being joined, as its web sign-up page is.
      AsyncData(:final value) => Theme(
        data: buildAppTheme(primaryColorHex: value.institution.primaryColorHex),
        child: _JoinFlow(form: value, link: link),
      ),
      AsyncError(:final error) => _JoinProblem(
        error: error,
        onRetry: () => ref.invalidate(signUpFormProvider(link.slug, link.onboardingToken)),
      ),
      _ => const _JoinLoading(),
    };
  }
}

class _JoinLoading extends StatelessWidget {
  const _JoinLoading();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: SkeletonScope(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: const [
          Skeleton(width: 48, height: 48),
          SizedBox(height: 20),
          Skeleton(width: 220, height: 28),
          SizedBox(height: 28),
          Skeleton(height: 56),
          SizedBox(height: 16),
          Skeleton(height: 56),
          SizedBox(height: 16),
          Skeleton(height: 56),
        ],
      ),
    ),
  );
}

class _JoinProblem extends StatelessWidget {
  const _JoinProblem({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final (title, message, retry) = switch (e) {
      OnboardingLinkProblem(:final message) => ("This link can't be used", message, false),
      ApiException(statusCode: 404) => (
        "We couldn't find that community",
        'Check the sign-up link, or ask the community for a new one.',
        false,
      ),
      _ => ("Couldn't open sign-up", ApiException.messageFor(e), true),
    };
    return AuthPage(
      icon: retry ? Icons.wifi_off_rounded : Icons.link_off_rounded,
      title: title,
      subtitle: message,
      footer: [
        if (retry) ...[
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
          const SizedBox(height: 10),
        ],
      ],
      action: OutlinedButton(
        onPressed: () => context.go(Routes.welcome),
        child: const Text('Back to the start'),
      ),
    );
  }
}

enum _Step {
  about('About you'),
  membership('Your membership'),
  password('Choose a password'),
  code('Check your email');

  _Step(this.title);
  final String title;
}

class _JoinFlow extends ConsumerStatefulWidget {
  const _JoinFlow({required this.form, required this.link});

  final SignUpForm form;
  final SignUpLink link;

  @override
  ConsumerState<_JoinFlow> createState() => _JoinFlowState();
}

class _JoinFlowState extends ConsumerState<_JoinFlow> {
  static const _resendAfter = 60;

  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _studentId = TextEditingController();
  final _programText = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  late final Map<String, TextEditingController> _textAnswers = {
    for (final q in widget.form.questions)
      if (q.options.isEmpty) q.id: TextEditingController(),
  };
  final _choiceAnswers = <String, String>{};

  int _index = 0;

  /// Set when the member chose to sign up with Apple or Google: their email comes from it, and
  /// there is no password or emailed code.
  SocialCredential? _social;

  /// Google's token has the name. Apple's doesn't, and Apple shares the name only once, so it is
  /// asked for only when Apple didn't give it.
  bool get _asksName => switch (_social) {
    null => true,
    SocialCredential(provider: SocialProvider.google) => false,
    SocialCredential(:final firstName, :final lastName) => firstName == null || lastName == null,
  };
  bool _terms = false;
  int? _year;
  bool _yearSkipped = false;
  DepartmentChoice? _department;
  String? _program;
  bool _typeProgram = false;
  bool _hidden = true;

  bool _busy = false;
  String? _error;
  bool _emailTaken = false;
  final _fieldErrors = <String, String>{};
  String? _notice;
  int _resendsLeft = 3;
  int _wait = 0;
  Timer? _timer;

  SignUpForm get form => widget.form;

  List<_Step> get _steps => [
    _Step.about,
    if (!form.skipsMembership) _Step.membership,
    if (_social == null) ...[_Step.password, _Step.code],
  ];

  _Step get _step => _steps[_index];

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [
      _first,
      _last,
      _email,
      _phone,
      _studentId,
      _programText,
      _password,
      _confirm,
      _code,
      ..._textAnswers.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _goTo(int index) => setState(() {
    _index = index;
    _error = null;
    _emailTaken = false;
    _notice = null;
    _fieldErrors.clear();
  });

  void _back() {
    // From the code step, going back lets the member fix their details; the code stays valid.
    if (_index > 0) _goTo(_step == _Step.code ? _steps.indexOf(_Step.password) : _index - 1);
  }

  // ---- Checks, one step at a time, in the web's words.

  bool _checkAbout() {
    final e = <String, String>{};
    if (_asksName) {
      if (_first.text.trim().length < 2) e['first'] = 'Enter your first name';
      if (_last.text.trim().length < 2) e['last'] = 'Enter your last name';
    }
    if (_social == null) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim())) {
        e['email'] = 'Enter a valid email';
      }
    }
    final phone = _phone.text.trim();
    if (phone.length < 9 || !RegExp(r'^[+0-9\s-]+$').hasMatch(phone)) {
      e['phone'] = 'Enter a valid mobile number';
    }
    if (!_terms) e['terms'] = 'Please confirm to continue';
    return _show(e);
  }

  bool _checkMembership() {
    final e = <String, String>{};
    if (form.studentIdRequired && _studentId.text.trim().isEmpty) {
      e['studentId'] = 'Enter your student or member ID';
    }
    if (form.yearMode == YearMode.required && _year == null) {
      e['year'] = 'Choose your graduation year';
    }
    for (final q in form.questions.where((q) => q.required)) {
      if (_answer(q).isEmpty) e['q:${q.id}'] = 'Required';
    }
    return _show(e);
  }

  bool _checkPassword() {
    final e = <String, String>{};
    if (_password.text.length < 8) e['password'] = 'At least 8 characters';
    if (_confirm.text != _password.text) e['confirm'] = 'The passwords do not match';
    return _show(e);
  }

  bool _show(Map<String, String> errors) {
    setState(() {
      _fieldErrors
        ..clear()
        ..addAll(errors);
      _error = null;
    });
    return errors.isEmpty;
  }

  String _answer(SignUpQuestion q) =>
      (q.options.isEmpty ? _textAnswers[q.id]!.text : _choiceAnswers[q.id] ?? '').trim();

  String? _blankToNull(String s) => s.trim().isEmpty ? null : s.trim();

  SignUpDetails _details() => SignUpDetails(
    firstName: _first.text.trim(),
    lastName: _last.text.trim(),
    email: _email.text.trim().toLowerCase(),
    phone: _phone.text.trim(),
    password: _password.text,
    studentId: form.linkStudentId ?? (form.asksStudentId ? _blankToNull(_studentId.text) : null),
    graduationYear: form.yearMode == YearMode.off ? null : _year,
    departmentId: _department?.id,
    program: _typeProgram ? _blankToNull(_programText.text) : _program,
    answers: {
      for (final q in form.questions)
        if (_answer(q).isNotEmpty) q.id: _answer(q),
    },
  );

  // ---- Actions.

  Future<void> _continue() async {
    switch (_step) {
      case _Step.about:
        if (_checkAbout()) await _next();
      case _Step.membership:
        if (_checkMembership()) await _next();
      case _Step.password:
        if (_checkPassword()) await _register();
      case _Step.code:
        await _verify();
    }
  }

  Future<void> _next() async {
    if (_index + 1 < _steps.length) return _goTo(_index + 1);
    await _registerWithSocial();
  }

  Future<void> _registerWithSocial() => _run(() async {
    final social = _social!;
    try {
      final result = await ref
          .read(joinRepositoryProvider)
          .registerWith(social, form.institution, _details(), widget.link);
      if (mounted) await _finish(result);
    } on ApiException catch (e) {
      // The proof expires. Past that, the member picks their account again.
      if (e.statusCode == 401 && mounted) {
        setState(() {
          _social = null;
          _index = 0;
        });
      }
      rethrow;
    }
  });

  Future<void> _finish(SignUpResult result) async {
    confirmHaptic();
    final messenger = ScaffoldMessenger.of(context);
    switch (result) {
      case SignedUp(:final session):
        await ref.read(sessionControllerProvider.notifier).signedIn(session);
        if (!mounted) return;
        context.go(Routes.home);
        messenger.showSnackBar(
          SnackBar(content: ToastContent('Welcome to ${form.institution.name}')),
        );
      case AwaitingReview():
        context.go(Routes.pending, extra: form.institution);
      case ApprovedSignInNeeded():
        context.go(Routes.welcome);
        unawaited(context.push(Routes.password, extra: form.institution));
        messenger.showSnackBar(
          const SnackBar(content: ToastContent('Your account is ready. Sign in to continue.')),
        );
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _emailTaken = false;
      _notice = null;
    });
    try {
      await action();
    } on Object catch (e, stack) {
      if (mounted) {
        setState(() {
          _error = ApiException.messageFor(e, stack);
          _emailTaken = e is ApiException && e.statusCode == 409;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() => _run(() async {
    await ref.read(joinRepositoryProvider).register(form.institution.slug, _details(), widget.link);
    _code.clear();
    _resendsLeft = 3;
    _goTo(_steps.indexOf(_Step.code));
    _startCountdown();
  });

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    await _run(() async {
      final result = await ref
          .read(joinRepositoryProvider)
          .verify(form.institution, _email.text.trim().toLowerCase(), code);
      if (mounted) await _finish(result);
    });
    if (_error != null) _code.clear();
  }

  Future<void> _resend() => _run(() async {
    await ref
        .read(joinRepositoryProvider)
        .resendCode(form.institution.slug, _email.text.trim().toLowerCase());
    setState(() {
      _resendsLeft--;
      _notice = 'We sent a new code.';
    });
    _code.clear();
    _startCountdown();
  });

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _wait = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_wait <= 1) t.cancel();
      if (mounted) setState(() => _wait--);
    });
  }

  void _openWeb(String path, String title) => openLink(
    context,
    ref.read(appConfigProvider).institutionWebUrl(form.institution.slug, path),
    title: title,
  );

  // ---- Layout.

  String get _subtitle => switch (_step) {
    _Step.about => switch (_social) {
      null => 'As it appears on your records, so the community can find you.',
      _ when _asksName => 'Add your name and mobile number to carry on.',
      final social =>
        'Your name and email come from ${social.provider.label}. '
            'Add your mobile number to carry on.',
    },
    _Step.membership => 'This helps the community confirm you belong.',
    _Step.password =>
      "You'll use it with ${unbreakable(_email.text.trim())} to sign in to "
          '${form.institution.name}.',
    _Step.code =>
      'Enter the 6-digit code we sent to ${unbreakable(_email.text.trim().toLowerCase())}. '
          'It expires in 15 minutes.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The code step is not counted as a step to fill in.
    final shown = _steps.where((s) => s != _Step.code).length;
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthPage(
        contentKey: ValueKey(_step),
        above: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InstitutionMark(institution: form.institution, size: 44),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Join ${form.institution.name}', style: theme.textTheme.titleMedium),
                      if (_step != _Step.code)
                        Text('Step ${_index + 1} of $shown', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.lg),
            _Progress(done: _step == _Step.code ? shown : _index + 1, of: shown),
          ],
        ),
        title: _step.title,
        subtitle: _subtitle,
        error: _error,
        footer: [
          if (_emailTaken) ...[
            OutlinedButton(
              onPressed: () => context.push(Routes.password, extra: form.institution),
              child: const Text('Sign in instead'),
            ),
            const SizedBox(height: 10),
          ],
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: Text(_notice!, textAlign: TextAlign.center),
            ),
        ],
        action: BusyButton(
          label: switch (_step) {
            _Step.password => 'Create account',
            _Step.code => 'Verify',
            _ when _index == _steps.length - 1 => 'Create account',
            _ => 'Continue',
          },
          busy: _busy,
          onPressed: _continue,
        ),
        children: [..._stepFields(theme), ..._afterButton()],
      ),
    );
  }

  List<Widget> _afterButton() => switch (_step) {
    _Step.about => [
      const SizedBox(height: Gap.sm),
      TextButton(
        onPressed: () => context.push(Routes.password, extra: form.institution),
        child: const Text('Already a member? Sign in'),
      ),
    ],
    _Step.code => [
      const SizedBox(height: 12),
      if (_resendsLeft > 0)
        TextButton(
          onPressed: _wait > 0 || _busy ? null : _resend,
          child: Text(_wait > 0 ? 'Send a new code in ${_wait}s' : 'Send a new code'),
        )
      else
        const Text(
          'No more new codes. Go back and send your details again.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.mutedForeground),
        ),
      TextButton(onPressed: () => _goTo(0), child: const Text('Wrong email? Change it')),
    ],
    _ => const [],
  };

  List<Widget> _stepFields(ThemeData theme) {
    switch (_step) {
      case _Step.about:
        return [
          if (_social case final social?) ...[
            _FixedValue(
              label: '${social.provider.label} account',
              value: social.email,
              helper: 'You will sign in with this account',
            ),
            if (_asksName) ...[
              _field(_first, 'first', 'First name', hints: const [AutofillHints.givenName]),
              _field(_last, 'last', 'Last name', hints: const [AutofillHints.familyName]),
            ],
            _field(
              _phone,
              'phone',
              'Mobile number',
              hint: '+233 20 000 0000',
              keyboard: TextInputType.phone,
              hints: const [AutofillHints.telephoneNumber],
              last: true,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy ? null : () => setState(() => _social = null),
                child: const Text('Use my email instead'),
              ),
            ),
          ] else ...[
            if (ref.watch(socialProvidersProvider) case final socials when socials.isNotEmpty) ...[
              for (final (i, provider) in socials.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                SocialButton(
                  provider: provider,
                  label: 'Sign up with ${provider.label}',
                  onPicked: (credential) async => setState(() {
                    _social = credential;
                    _first.text = credential.firstName ?? _first.text;
                    _last.text = credential.lastName ?? _last.text;
                    _error = null;
                    _emailTaken = false;
                    _fieldErrors.clear();
                  }),
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: Gap.lg),
                child: Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: Gap.md),
                      child: Text('or', style: TextStyle(color: AppColors.mutedForeground)),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
              ),
            ],
            AutofillGroup(
              child: Column(
                children: [
                  _field(_first, 'first', 'First name', hints: const [AutofillHints.givenName]),
                  _field(_last, 'last', 'Last name', hints: const [AutofillHints.familyName]),
                  _field(
                    _email,
                    'email',
                    'Email address',
                    keyboard: TextInputType.emailAddress,
                    hints: const [AutofillHints.email],
                  ),
                  _field(
                    _phone,
                    'phone',
                    'Mobile number',
                    hint: '+233 20 000 0000',
                    keyboard: TextInputType.phone,
                    hints: const [AutofillHints.telephoneNumber],
                    last: true,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          _TermsBox(
            checked: _terms,
            error: _fieldErrors['terms'],
            onChanged: (v) => setState(() => _terms = v),
            onTerms: () => _openWeb('terms', 'Terms of use'),
            onPrivacy: () => _openWeb('privacy', 'Privacy policy'),
          ),
        ];
      case _Step.membership:
        return [
          if (form.linkStudentId != null)
            _FixedValue(
              label: 'Student ID',
              value: form.linkStudentId!,
              helper: 'From your registration link',
            )
          else if (form.asksStudentId)
            _field(
              _studentId,
              'studentId',
              form.studentIdRequired ? 'Student or member ID' : 'Student or member ID (optional)',
            ),
          if (form.yearMode != YearMode.off)
            PickField<int?>(
              label: form.yearMode == YearMode.optional
                  ? 'Graduation year (optional)'
                  : 'Graduation year',
              value: _year == null
                  ? (_yearSkipped ? 'Not given' : null)
                  : form.yearChoices
                        .firstWhere(
                          (c) => c.year == _year,
                          orElse: () => YearChoice(_year!, '$_year'),
                        )
                        .label,
              error: _fieldErrors['year'],
              sheetTitle: 'Graduation year',
              options: [
                if (form.yearMode == YearMode.optional) const PickOption(null, 'Prefer not to say'),
                for (final c in form.yearChoices) PickOption(c.year, c.label),
              ],
              selected: _year,
              onPicked: (y) => setState(() {
                _year = y;
                _yearSkipped = y == null;
              }),
            ),
          if (form.departments.isNotEmpty)
            PickField<DepartmentChoice>(
              label: 'Department (optional)',
              value: _department?.name,
              sheetTitle: 'Department',
              options: [for (final d in form.departments) PickOption(d, d.name)],
              selected: _department,
              onPicked: (d) => setState(() => _department = d),
            ),
          if (form.programs != null) ..._programFields(),
          for (final q in form.questions) _question(q),
        ];
      case _Step.password:
        return [
          AutofillGroup(
            child: Column(
              children: [
                _field(
                  _password,
                  'password',
                  'Password',
                  obscure: _hidden,
                  hints: const [AutofillHints.newPassword],
                  suffix: IconButton(
                    tooltip: _hidden ? 'Show password' : 'Hide password',
                    icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  ),
                ),
                _field(
                  _confirm,
                  'confirm',
                  'Type it again',
                  obscure: _hidden,
                  hints: const [AutofillHints.newPassword],
                  last: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.xs),
          PasswordChecks(password: _password, confirm: _confirm),
        ];
      case _Step.code:
        return [
          CodeField(
            controller: _code,
            hasError: _error != null,
            onCompleted: (_) => unawaited(_verify()),
          ),
        ];
    }
  }

  List<Widget> _programFields() {
    final options = form.programs!;
    if (options.isEmpty || _typeProgram) {
      return [
        _field(_programText, 'program', 'Programme of study (optional)'),
        if (options.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _typeProgram = false),
              child: const Text('Choose from the list instead'),
            ),
          ),
      ];
    }
    return [
      PickField<String>(
        label: 'Programme of study (optional)',
        value: _program,
        sheetTitle: 'Programme of study',
        options: [
          for (final p in options) PickOption(p, p),
          const PickOption(_notListed, 'Not listed, type it'),
        ],
        selected: _program,
        onPicked: (p) => setState(() {
          if (p == _notListed) {
            _typeProgram = true;
            _program = null;
          } else {
            _program = p;
          }
        }),
      ),
    ];
  }

  static const _notListed = '\u0000not-listed';

  Widget _question(SignUpQuestion q) {
    final label = q.required ? q.label : '${q.label} (optional)';
    if (q.options.isEmpty) return _field(_textAnswers[q.id]!, 'q:${q.id}', label);
    return PickField<String>(
      label: label,
      value: _choiceAnswers[q.id],
      error: _fieldErrors['q:${q.id}'],
      sheetTitle: q.label,
      options: [for (final o in q.options) PickOption(o, o)],
      selected: _choiceAnswers[q.id],
      onPicked: (v) => setState(() {
        if (v == null) {
          _choiceAnswers.remove(q.id);
        } else {
          _choiceAnswers[q.id] = v;
        }
      }),
    );
  }

  Widget _field(
    TextEditingController controller,
    String key,
    String label, {
    String? hint,
    TextInputType? keyboard,
    List<String>? hints,
    bool obscure = false,
    bool last = false,
    Widget? suffix,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextField(
      controller: controller,
      keyboardType: keyboard,
      autofillHints: hints,
      obscureText: obscure,
      autocorrect: !obscure && keyboard != TextInputType.emailAddress,
      textCapitalization: keyboard == null && !obscure
          ? TextCapitalization.words
          : TextCapitalization.none,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      onChanged: (_) {
        if (_fieldErrors.containsKey(key)) setState(() => _fieldErrors.remove(key));
      },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: _fieldErrors[key],
        suffixIcon: suffix,
      ),
    ),
  );
}

/// How far through the steps the member is: one bar per step, each filling as it is reached.
class _Progress extends StatelessWidget {
  const _Progress({required this.done, required this.of});

  final int done;
  final int of;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < of; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: ColoredBox(
                color: AppColors.border,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: i < done ? 1 : 0),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 380),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: value,
                      child: Container(height: 5, color: colors.primary),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TermsBox extends StatelessWidget {
  const _TermsBox({
    required this.checked,
    required this.onChanged,
    required this.onTerms,
    required this.onPrivacy,
    this.error,
  });

  final bool checked;
  final String? error;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTerms;
  final VoidCallback onPrivacy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => onChanged(!checked),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(value: checked, onChanged: (v) => onChanged(v ?? false)),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    "I'm 18 or older, and I accept the terms of use and privacy policy.",
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 4),
            child: Text(
              error!,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(left: 44),
          child: Wrap(
            spacing: 4,
            children: [
              TextButton(onPressed: onTerms, child: const Text('Terms of use')),
              TextButton(onPressed: onPrivacy, child: const Text('Privacy policy')),
            ],
          ),
        ),
      ],
    );
  }
}

/// A value the member can't change here, shown where its field would be.
class _FixedValue extends StatelessWidget {
  const _FixedValue({required this.label, required this.value, required this.helper});

  final String label;
  final String value;
  final String helper;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, helperText: helper, enabled: false),
        child: Text(value, style: theme.textTheme.bodyLarge),
      ),
    );
  }
}
