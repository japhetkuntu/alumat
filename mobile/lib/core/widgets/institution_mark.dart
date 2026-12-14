import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// An institution's logo, or its initial on its own colour when it has no logo.
class InstitutionMark extends StatelessWidget {
  const InstitutionMark({required this.institution, this.size = 40, super.key});

  final InstitutionSummary institution;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = parseHexColor(institution.primaryColorHex) ?? AppColors.platformPrimary;
    final initial = institution.name.trim().isEmpty
        ? '?'
        : institution.name.trim()[0].toUpperCase();
    final fallback = ColoredBox(
      color: color,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                ? Colors.white
                : AppColors.foreground,
            fontWeight: FontWeight.w700,
            fontSize: size * 0.45,
          ),
        ),
      ),
    );

    final logo = institution.logoUrl;
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: logo == null || logo.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: logo,
                fit: BoxFit.contain,
                placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
