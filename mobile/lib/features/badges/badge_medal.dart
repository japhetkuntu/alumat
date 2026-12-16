import 'dart:math' as math;

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/features/badges/badges.dart';
import 'package:material_ui/material_ui.dart';

/// A badge as a struck medal: a scalloped rim in its metal and the icon in the middle. One that
/// hasn't been earned yet is the same medal in plain grey, with a padlock.
class BadgeMedal extends StatelessWidget {
  const BadgeMedal(this.kind, {required this.size, this.locked = false, super.key});

  final BadgeKind kind;
  final double size;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final (light, dark) = locked ? (const Color(0xFFE9E6DE), const Color(0xFFCFCBC0)) : kind.colors;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MedalPainter(light, dark, shadow: !locked),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              kind.icon,
              size: size * 0.42,
              color: locked ? const Color(0xFF9C978A) : Colors.white,
            ),
            if (locked)
              Positioned(
                right: size * 0.04,
                bottom: size * 0.04,
                child: Container(
                  width: size * 0.32,
                  height: size * 0.32,
                  decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                  child: Icon(
                    Icons.lock_rounded,
                    size: size * 0.19,
                    color: AppColors.mutedForeground,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MedalPainter extends CustomPainter {
  const _MedalPainter(this.light, this.dark, {required this.shadow});

  final Color light;
  final Color dark;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.width / 2;
    final rim = Path();
    const points = 180;
    for (var i = 0; i <= points; i++) {
      final a = i / points * 2 * math.pi;
      final d = r * (0.955 + 0.045 * math.cos(a * 18));
      final p = centre + Offset(math.cos(a), math.sin(a)) * d;
      if (i == 0) {
        rim.moveTo(p.dx, p.dy);
      } else {
        rim.lineTo(p.dx, p.dy);
      }
    }
    rim.close();
    if (shadow) canvas.drawShadow(rim, dark, r * 0.12, false);
    final box = Rect.fromCircle(center: centre, radius: r);
    Paint metal(Alignment from, Alignment to) =>
        Paint()
          ..shader = LinearGradient(begin: from, end: to, colors: [light, dark]).createShader(box);
    canvas
      ..drawPath(rim, metal(Alignment.topLeft, Alignment.bottomRight))
      // The face is lit from the other side, which is what makes it look pressed in.
      ..drawCircle(centre, r * 0.78, metal(Alignment.bottomRight, Alignment.topLeft))
      ..drawCircle(centre, r * 0.70, metal(Alignment.topLeft, Alignment.bottomRight))
      ..drawCircle(
        centre,
        r * 0.70,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.025
          ..color = Colors.white.withValues(alpha: 0.45),
      );
  }

  @override
  bool shouldRepaint(_MedalPainter old) =>
      old.light != light || old.dark != dark || old.shadow != shadow;
}
