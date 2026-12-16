import 'dart:async';
import 'dart:math' as math;

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A short moment for something worth being pleased about: a tick pops in the middle of the
/// screen with a burst around it, then fades by itself. It never blocks a touch.
void celebrate(OverlayState overlay, {required String title, required String message}) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Celebration(
      title: title,
      message: message,
      onDone: () => entry
        ..remove()
        ..dispose(),
    ),
  );
  overlay.insert(entry);
  unawaited(HapticFeedback.heavyImpact());
}

class _Celebration extends StatefulWidget {
  const _Celebration({required this.title, required this.message, required this.onDone});

  final String title;
  final String message;
  final VoidCallback onDone;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100));

  @override
  void initState() {
    super.initState();
    unawaited(_c.forward().then((_) => widget.onDone()));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _at(double from, double to, Curve curve) =>
      curve.transform(((_c.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final opacity = _at(0, 0.08, Curves.easeOut) * (1 - _at(0.84, 1, Curves.easeIn));
          final pop = still ? 1.0 : _at(0.04, 0.32, Curves.easeOutBack);
          return Opacity(
            opacity: opacity,
            child: Center(
              child: Material(
                color: AppColors.surface,
                elevation: 10,
                shadowColor: Colors.black26,
                borderRadius: BorderRadius.circular(Corner.sheet),
                child: Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 16, 32, 26),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox.square(
                          dimension: 140,
                          child: CustomPaint(
                            painter: _Burst(
                              still ? 1 : _at(0.12, 0.55, Curves.easeOutCubic),
                              theme.colorScheme.primary,
                            ),
                            child: Center(
                              child: Transform.scale(
                                scale: pop,
                                child: Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 48,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Text(widget.title, style: theme.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text(widget.message, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Dots flying out from the tick and shrinking away.
class _Burst extends CustomPainter {
  const _Burst(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final centre = size.center(Offset.zero);
    for (var i = 0; i < 12; i++) {
      final angle = i * math.pi / 6;
      final distance = 44 + (i.isEven ? 24 : 15) * t;
      canvas.drawCircle(
        centre + Offset(math.cos(angle), math.sin(angle)) * distance,
        (i.isEven ? 5.5 : 3.5) * (1 - t),
        Paint()..color = color.withValues(alpha: i.isEven ? 1 : 0.55),
      );
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.t != t || old.color != color;
}
