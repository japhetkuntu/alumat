import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A grey block standing in for content that is loading. Blocks under one [SkeletonScope] pulse
/// together, slowly, so a loading screen reads as one calm shape rather than many flickers.
class Skeleton extends StatelessWidget {
  const Skeleton({this.width, this.height = 14, super.key});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final pulse = SkeletonScope.of(context);
    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.muted,
        borderRadius: BorderRadius.circular(Corner.small / 2),
      ),
    );
    if (pulse == null) return box;
    return FadeTransition(opacity: pulse, child: box);
  }
}

/// Drives the pulse for every [Skeleton] below it, and hides them all from screen readers behind
/// one "Loading" label.
class SkeletonScope extends StatefulWidget {
  const SkeletonScope({required this.child, this.label = 'Loading', this.caption, super.key});

  final Widget child;
  final String label;

  /// Floats near the bottom of a full-page skeleton, to say what is loading.
  final Widget? caption;

  static Animation<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Pulse>()?.animation;

  @override
  State<SkeletonScope> createState() => _SkeletonScopeState();
}

class _SkeletonScopeState extends State<SkeletonScope> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);
  late final Animation<double> _opacity = Tween<double>(
    begin: 1,
    end: 0.45,
  ).chain(CurveTween(curve: Curves.easeInOut)).animate(_controller);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final skeleton = Semantics(
      label: widget.label,
      child: ExcludeSemantics(
        child: _Pulse(
          animation: reduceMotion ? const AlwaysStoppedAnimation(1) : _opacity,
          child: widget.child,
        ),
      ),
    );
    final caption = widget.caption;
    if (caption == null) return skeleton;
    return Stack(
      children: [
        skeleton,
        Positioned(
          left: Gap.page,
          right: Gap.page,
          bottom: Gap.xxl,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(Corner.sheet),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.foreground.withValues(alpha: 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.sm, Gap.lg, Gap.sm),
                child: caption,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Pulse extends InheritedWidget {
  const _Pulse({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_Pulse old) => old.animation != animation;
}

/// The loading shape of a list row: a square on the left, two lines of text.
class SkeletonRow extends StatelessWidget {
  const SkeletonRow({this.leadingSize = 44, super.key});

  final double leadingSize;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
    child: Row(
      children: [
        Skeleton(width: leadingSize, height: leadingSize),
        const SizedBox(width: Gap.md),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Skeleton(width: 180, height: 15),
              SizedBox(height: Gap.sm),
              Skeleton(width: 120, height: 12),
            ],
          ),
        ),
      ],
    ),
  );
}
