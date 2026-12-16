import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/empty_scenes.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/reveal.dart';
import 'package:material_ui/material_ui.dart';

export 'package:alumunion_app/core/widgets/empty_scenes.dart' show Scene;

/// Something failed to load. Says what, in plain words, and offers to try again.
class ErrorState extends StatelessWidget {
  const ErrorState({required this.error, required this.onRetry, this.title, super.key});

  final Object error;
  final VoidCallback onRetry;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title ?? "This couldn't load", style: theme.textTheme.titleMedium),
          const SizedBox(height: Gap.xs),
          Text(
            ApiException.messageFor(error),
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
          ),
          const SizedBox(height: Gap.lg),
          OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(minimumSize: const Size(120, 44)),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

/// Nothing here yet. A drawing of what will appear, why it's empty, what the member can do about
/// it, and, where the feature needs explaining, how it works in [steps].
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.scene,
    required this.title,
    this.message,
    this.steps = const [],
    this.action,
    this.onAction,
    super.key,
  });

  final Scene scene;
  final String title;
  final String? message;
  final List<String> steps;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SceneArt(scene),
          const SizedBox(height: Gap.lg),
          Reveal(
            order: 3,
            child: Column(
              children: [
                Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                if (message != null) ...[
                  const SizedBox(height: Gap.xs),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Text(
                      message!,
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
                if (steps.isNotEmpty) ...[
                  const SizedBox(height: Gap.lg),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Panel(
                      child: Column(
                        children: [
                          for (final (i, step) in steps.indexed) ...[
                            if (i > 0) const SizedBox(height: Gap.md),
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.10),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: theme.textTheme.labelLarge?.copyWith(color: primary),
                                  ),
                                ),
                                const SizedBox(width: Gap.md),
                                Expanded(child: Text(step, style: theme.textTheme.bodyMedium)),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (action != null) ...[
                  const SizedBox(height: Gap.lg),
                  FilledButton(
                    onPressed: onAction,
                    style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
                    child: Text(action!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// An empty section inside a page that has other things on it: one quiet row, not a whole drawing.
class EmptyNote extends StatelessWidget {
  const EmptyNote({required this.icon, required this.text, super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Reveal(
      child: Panel(
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(Corner.control),
              ),
              child: SizedBox.square(dimension: 44, child: Icon(icon, size: 22, color: primary)),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
