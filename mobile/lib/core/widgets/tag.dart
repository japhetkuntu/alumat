import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

enum TagTone { neutral, success, warning, danger, brand }

/// A short status word ("Going", "Paid", "Overdue"). Colour backs up the word, never replaces it.
class Tag extends StatelessWidget {
  const Tag(this.text, {this.tone = TagTone.neutral, super.key});

  final String text;
  final TagTone tone;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final (fg, bg) = switch (tone) {
      TagTone.neutral => (AppColors.mutedForeground, AppColors.muted),
      TagTone.success => (const Color(0xFF15803D), const Color(0x1A16A34A)),
      TagTone.warning => (AppColors.warningForeground, const Color(0x29F59E0B)),
      TagTone.danger => (AppColors.destructive, const Color(0x1AB94A48)),
      TagTone.brand => (primary, primary.withValues(alpha: 0.10)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Corner.small)),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg, height: 1.2),
      ),
    );
  }
}
