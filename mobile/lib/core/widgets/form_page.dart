import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/discard_guard.dart';
import 'package:material_ui/material_ui.dart';

/// The layout every sign-in step shares: a heading, a line of explanation, then the form.
class FormPage extends StatelessWidget {
  const FormPage({
    required this.title,
    required this.children,
    this.subtitle,
    this.leading,
    this.guard,
    this.guardAlso = false,
    super.key,
  });

  /// The fields to ask about before the page is left with them changed. Null never asks.
  final List<TextEditingController>? guard;

  /// Something besides text has changed, such as a chosen photo.
  final bool guardAlso;

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final page = _page(context);
    final fields = guard;
    return fields == null
        ? page
        : DiscardGuard(controllers: fields, alsoChanged: guardAlso, child: page);
  }

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          children: [
            if (leading != null) ...[leading!, const SizedBox(height: 20)],
            Text(title, style: theme.textTheme.headlineSmall),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
              ),
            ],
            const SizedBox(height: 28),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A full-width primary button that shows progress while [busy].
class BusyButton extends StatelessWidget {
  const BusyButton({required this.label, required this.onPressed, this.busy = false, super.key});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(label),
  );
}

/// An error message under a form, read out by screen readers when it appears.
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = message;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        liveRegion: true,
        child: Text(text, style: const TextStyle(color: AppColors.destructive)),
      ),
    );
  }
}
