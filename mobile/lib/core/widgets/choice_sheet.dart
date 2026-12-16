import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class Choice<T> {
  const Choice(this.value, this.icon, this.title, [this.subtitle]);

  final T value;
  final IconData icon;
  final String title;
  final String? subtitle;
}

/// A short list of ways to do something ("Take a photo", "Choose from photos"), as large tiles in
/// a bottom sheet. Null if the member closes it.
Future<T?> showChoices<T>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.background,
  builder: (context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: Gap.lg),
            for (final (i, c) in choices.indexed) ...[
              if (i > 0) const SizedBox(height: Gap.sm + 2),
              Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(Corner.card),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick().ignore();
                    Navigator.pop(context, c.value);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.md + 2),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(Corner.control),
                          ),
                          child: Icon(c.icon, color: primary),
                        ),
                        const SizedBox(width: Gap.md + 2),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.title, style: theme.textTheme.titleMedium),
                              if (c.subtitle != null) ...[
                                const SizedBox(height: 2),
                                Text(c.subtitle!, style: theme.textTheme.bodySmall),
                              ],
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.mutedForeground),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  },
);
