import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/pressable.dart';
import 'package:alumunion_app/core/widgets/reveal.dart';
import 'package:material_ui/material_ui.dart';

/// A white rounded surface with no border: the app's one container style. The page behind it is
/// a shade darker, which is all that sets it apart.
class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.padding = const EdgeInsets.all(Gap.lg),
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    final surface = Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.card)),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
    return onTap == null ? surface : Pressable(child: surface);
  }
}

/// A screen section's heading, with an optional action on the right ("See all").
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {this.subtitle, this.action, this.onAction, super.key});

  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Row(
        crossAxisAlignment: subtitle == null ? CrossAxisAlignment.center : CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(title, style: theme.textTheme.titleMedium)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                // Text flush with the panel's right edge; the touch area stays 44pt tall.
                padding: const EdgeInsets.only(left: Gap.md),
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                textStyle: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}

/// Rows inside one panel, separated by hairlines rather than gaps. The first few settle in one
/// after the other when the list appears.
class PanelList extends StatelessWidget {
  const PanelList({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: Gap.lg),
          if (i < 6) Reveal(order: i, child: children[i]) else children[i],
        ],
      ],
    ),
  );
}
