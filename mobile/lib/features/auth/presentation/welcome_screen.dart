import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/open_link.dart';
import 'package:alumunion_app/core/widgets/brand_mark.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/join/join_links.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The first screen when signed out. Platform-branded: nothing here names any institution unless
/// this phone was signed in to it before.
///
/// The top half is the AlumUnion mark and one plain line on what the app is for; the bottom half
/// holds the ways in. It scrolls when the text is large or the phone is short.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final last = ref.watch(sessionControllerProvider).value?.lastInstitution;
    final config = ref.watch(appConfigProvider);

    void openWeb(String path, String title) =>
        openLink(context, config.platformWebUrl(path), title: title);

    final brand = ColoredBox(
      color: AppColors.platformPrimary,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BrandMark(size: 32),
                  const SizedBox(width: Gap.md),
                  Text(
                    'AlumUnion',
                    style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                  ),
                ],
              ),
              const Spacer(),
              const SizedBox(height: Gap.xl),
              const _CardPreview(),
              const Spacer(),
              const SizedBox(height: Gap.xl),
              Text(
                'Your dues, events and classmates, in one place.',
                style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: Gap.md),
              Text(
                'For members of alumni associations that run on AlumUnion.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: Colors.white.withValues(alpha: 0.82),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final signIn = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Sign in to your community', style: theme.textTheme.titleLarge),
            const SizedBox(height: Gap.lg),
            if (last != null) ...[
              Panel(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
                onTap: () => context.push(Routes.password, extra: last),
                child: Row(
                  children: [
                    InstitutionMark(institution: last, size: 44),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(last.name, style: theme.textTheme.titleMedium),
                          Text('Sign in with your password', style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.mutedForeground),
                  ],
                ),
              ),
              const SizedBox(height: Gap.md),
            ],
            FilledButton(
              onPressed: () => context.push(Routes.email),
              child: Text(last == null ? 'Continue with email' : 'Use an email code instead'),
            ),
            const SizedBox(height: Gap.sm),
            Text(
              "We'll email you a 6-digit code. No password needed.",
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: Gap.lg),
            const Divider(height: 1),
            const SizedBox(height: Gap.sm),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('New here?', style: theme.textTheme.bodyMedium),
                TextButton(
                  onPressed: () => _showJoinHelp(context),
                  child: const Text('Join a community'),
                ),
              ],
            ),
            _Terms(
              onTerms: () => openWeb('terms', 'Terms of use'),
              onPrivacy: () => openWeb('privacy', 'Privacy policy'),
            ),
          ],
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status-bar text over the blue.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: brand),
                    signIn,
                  ],
                ),
              ),
            ),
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

/// A member's card as Home shows it, with made-up details, so the first screen shows the app
/// itself rather than a picture. Decorative: screen readers skip it.
class _CardPreview extends StatelessWidget {
  const _CardPreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget fact(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
            fontFeatures: tabularFigures,
          ),
        ),
      ],
    );
    return ExcludeSemantics(
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: Colors.black.withValues(alpha: 0.12)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        color: AppColors.muted,
                        alignment: Alignment.center,
                        child: Text('AM', style: theme.textTheme.titleSmall),
                      ),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Ama Mensah', style: theme.textTheme.titleMedium),
                            Text('Class of 2015', style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  const Divider(height: 1),
                  const SizedBox(height: Gap.md),
                  Row(
                    children: [
                      Expanded(child: fact('Member number', 'ALU-2015-0142')),
                      const Tag('Active member', tone: TagTone.success),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  Row(
                    children: [
                      Expanded(child: fact('2026 dues', 'Paid on 14 Feb')),
                      Expanded(child: fact('Next event', 'Homecoming, 7 Mar')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "By continuing you agree to the Terms of use and Privacy policy", each a link, wrapping as
/// one sentence.
class _Terms extends StatefulWidget {
  const _Terms({required this.onTerms, required this.onPrivacy});

  final VoidCallback onTerms;
  final VoidCallback onPrivacy;

  @override
  State<_Terms> createState() => _TermsState();
}

class _TermsState extends State<_Terms> {
  late final _terms = TapGestureRecognizer()..onTap = () => widget.onTerms();
  late final _privacy = TapGestureRecognizer()..onTap = () => widget.onPrivacy();

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final link = style?.copyWith(
      color: AppColors.foreground,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.borderEmphasis,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.sm),
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            const TextSpan(text: 'By continuing you agree to the '),
            TextSpan(text: 'Terms\u00A0of\u00A0use', style: link, recognizer: _terms),
            const TextSpan(text: ' and '),
            TextSpan(text: 'Privacy\u00A0policy', style: link, recognizer: _privacy),
            const TextSpan(text: '.'),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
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
