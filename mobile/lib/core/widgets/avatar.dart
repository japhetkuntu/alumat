import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// A person: their photo, or their initials. Round, so people are never mistaken for
/// institutions (which are square).
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({required this.name, this.photoUrl, this.size = 44, super.key});

  final String name;
  final String? photoUrl;
  final double size;

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: AppColors.muted,
      alignment: Alignment.center,
      child: Text(
        initials(name),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: FontWeight.w600,
          color: AppColors.mutedForeground,
        ),
      ),
    );
    final url = photoUrl;
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: url == null || url.isEmpty
              ? fallback
              : CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                  errorWidget: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
