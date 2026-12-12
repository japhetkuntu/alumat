import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:material_ui/material_ui.dart';

/// A person in a list: photo, name, and one or two lines about them.
class MemberTile extends StatelessWidget {
  const MemberTile({
    required this.name,
    required this.onTap,
    this.photoUrl,
    this.line1,
    this.line2,
    this.trailing,
    super.key,
  });

  final String name;
  final String? photoUrl;
  final String? line1;
  final String? line2;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
        child: Row(
          children: [
            PersonAvatar(name: name, photoUrl: photoUrl),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleSmall?.copyWith(fontSize: 15)),
                  if (line1 != null && line1!.isNotEmpty)
                    Text(
                      line1!,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (line2 != null && line2!.isNotEmpty)
                    Text(
                      line2!,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: Gap.sm), trailing!],
          ],
        ),
      ),
    );
  }
}
