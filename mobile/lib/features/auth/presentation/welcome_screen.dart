import 'dart:async';

import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/open_link.dart';
import 'package:alumunion_app/core/widgets/brand_mark.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/pressable.dart';
import 'package:alumunion_app/core/widgets/reveal.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:alumunion_app/features/auth/domain/sign_in_models.dart';
import 'package:alumunion_app/features/auth/presentation/email_sign_in_flow.dart';
import 'package:alumunion_app/features/auth/presentation/social_button.dart';
import 'package:alumunion_app/features/auth/presentation/welcome_picture.dart';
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
    final socials = ref.watch(socialProvidersProvider);

    Future<void> signInWith(SocialCredential credential) async {
      final router = GoRouter.of(context);
      final choice = await ref.read(emailSignInFlowProvider.notifier).continueWith(credential);
      switch (choice) {
        case null:
          unawaited(router.push(Routes.accounts));
        case AwaitingApproval(:final institution):
          router.go(Routes.pending, extra: institution);
        case SignedIn():
          router.go(Routes.home);
      }
    }

    void openWeb(String path, String title) =>
        openLink(context, config.platformWebUrl(path), title: title);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status-bar text over the blue.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.platformPrimary,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final hero = SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Reveal(
                      child: Row(
                        children: [
                          const BrandMark(size: 32),
                          const SizedBox(width: Gap.md),
                          Text(
                            'AlumUnion',
                            style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const _PictureSpace(),
                    const SizedBox(height: Gap.xl),
                    Reveal(
                      order: 4,
                      child: Text(
                        'Your dues, events and people, in one place.',
                        style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Reveal(
                      order: 5,
                      child: Text(
                        'For members of associations and communities that run on AlumUnion.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: Colors.white.withValues(alpha: 0.82),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );

            final ways = Material(
              color: AppColors.background,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Corner.sheet)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (last != null) ...[
                        Text('Welcome back', style: theme.textTheme.titleLarge),
                        const SizedBox(height: Gap.md),
                        Panel(
                          padding: const EdgeInsets.all(Gap.md),
                          onTap: () => context.push(Routes.password, extra: last),
                          child: Row(
                            children: [
                              InstitutionMark(institution: last, size: 48),
                              const SizedBox(width: Gap.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(last.name, style: theme.textTheme.titleMedium),
                                    Text(
                                      'Sign in with your password',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right, color: AppColors.mutedForeground),
                            ],
                          ),
                        ),
                        const SizedBox(height: Gap.md),
                      ],
                      Pressable(
                        child: FilledButton.icon(
                          onPressed: () => context.push(Routes.email),
                          icon: const Icon(Icons.mail_outline_rounded, size: 20),
                          label: Text(
                            last == null ? 'Continue with email' : 'Use an email code instead',
                          ),
                        ),
                      ),
                      for (final provider in socials) ...[
                        const SizedBox(height: 10),
                        SocialButton(
                          provider: provider,
                          label: 'Continue with ${provider.label}',
                          onPicked: signInWith,
                        ),
                      ],
                      const SizedBox(height: 10),
                      Pressable(
                        child: OutlinedButton(
                          onPressed: () => context.push(Routes.find),
                          child: const Text('Join a community'),
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                      _Terms(
                        onTerms: () => openWeb('terms', 'Terms of use'),
                        onPrivacy: () => openWeb('privacy', 'Privacy policy'),
                      ),
                    ],
                  ),
                ),
              ),
            );

            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: hero),
                      ways,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The room left between the mark and the words. The picture is drawn as large as that room allows,
/// and left out only when it would be too small to read, so the buttons never move off screen for it.
class _PictureSpace extends StatelessWidget {
  const _PictureSpace();

  /// About half of the picture's full size.
  static const _smallest = 150.0;

  @override
  Widget build(BuildContext context) => Expanded(
    // The fixed height stops the scrolling page from asking the LayoutBuilder how tall it wants
    // to be, which it cannot answer. Expanded still gives it all the room that is left.
    child: SizedBox(
      height: 0,
      child: LayoutBuilder(
        builder: (context, space) => space.maxHeight < _smallest
            ? const SizedBox.shrink()
            : const Padding(
                padding: EdgeInsets.only(top: Gap.lg),
                child: Center(child: WelcomePicture()),
              ),
      ),
    ),
  );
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
