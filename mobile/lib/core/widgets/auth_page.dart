import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/reveal.dart';
import 'package:material_ui/material_ui.dart';

/// The layout every step of signing in and signing up shares.
///
/// What the step is and what it asks for scroll; the main button, and anything that went wrong
/// pressing it, stay at the bottom of the screen: under the thumb, and above the keyboard when
/// that is up.
class AuthPage extends StatelessWidget {
  const AuthPage({
    required this.title,
    this.subtitle,
    this.icon,
    this.mark,
    this.above,
    this.children = const [],
    this.error,
    this.footer = const [],
    this.action,
    this.contentKey,
    super.key,
  });

  final String title;
  final String? subtitle;

  /// What heads the step: an [icon] in a tinted tile, or a [mark] such as a community's logo.
  final IconData? icon;
  final Widget? mark;

  /// Shown above the heading and kept still between steps, such as sign-up's progress.
  final Widget? above;
  final List<Widget> children;

  final String? error;

  /// Shown with [error], above [action]: a notice, or a way out of the error.
  final List<Widget> footer;
  final Widget? action;

  /// Changes when the page moves to another step, so the new one settles in from the top.
  final Key? contentKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final head = mark ?? (icon == null ? null : AuthIcon(icon!));
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          key: contentKey,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xs, Gap.xl, Gap.xl),
          children: [
            if (above != null) ...[above!, const SizedBox(height: Gap.xl)],
            if (head != null) ...[
              Reveal(
                child: Align(alignment: Alignment.centerLeft, child: head),
              ),
              const SizedBox(height: 20),
            ],
            Reveal(order: 1, child: Text(title, style: theme.textTheme.headlineMedium)),
            if (subtitle != null) ...[
              const SizedBox(height: 10),
              Reveal(
                order: 2,
                child: Text(
                  subtitle!,
                  style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
                ),
              ),
            ],
            const SizedBox(height: 28),
            if (children.isNotEmpty)
              Reveal(
                order: 3,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
          ],
        ),
      ),
      // Docked as the scaffold's bottom bar, so a toast appears above the button, not over it.
      bottomNavigationBar: action == null && error == null && footer.isEmpty
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [FormError(error), ...footer, ?action],
                  ),
                ),
              ),
            ),
    );
  }
}

/// An icon on a soft square of the current primary colour.
class AuthIcon extends StatelessWidget {
  const AuthIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Corner.card),
      ),
      child: Icon(icon, size: 28, color: primary),
    );
  }
}

/// What a new password needs, each line ticking itself off as the member types.
class PasswordChecks extends StatelessWidget {
  const PasswordChecks({required this.password, required this.confirm, super.key});

  final TextEditingController password;
  final TextEditingController confirm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([password, confirm]),
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Check('8 or more characters', met: password.text.length >= 8),
        const SizedBox(height: Gap.sm),
        _Check('Both match', met: password.text.isNotEmpty && password.text == confirm.text),
      ],
    ),
  );
}

class _Check extends StatelessWidget {
  const _Check(this.label, {required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      checked: met,
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: met ? AppColors.success : AppColors.surface,
              border: Border.all(color: met ? AppColors.success : AppColors.border, width: 1.5),
            ),
            child: AnimatedScale(
              scale: met ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: const Icon(Icons.check, size: 15, color: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: met ? AppColors.foreground : AppColors.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}
