import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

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

/// Nothing here yet. Explains why, and what the member can do about it, if anything.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.title,
    this.message,
    this.action,
    this.onAction,
    this.icon,
    super.key,
  });

  final String title;
  final String? message;
  final String? action;
  final VoidCallback? onAction;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 28, color: AppColors.mutedForeground),
            const SizedBox(height: Gap.md),
          ],
          Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: Gap.xs),
            Text(
              message!,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              textAlign: TextAlign.center,
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: Gap.lg),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(minimumSize: const Size(160, 44)),
              child: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}
