import 'package:material_ui/material_ui.dart';

/// Eases its child in: a short fade and a small rise, started [order] steps after the first.
///
/// Used for the sections of a screen on first show, so content settles in rather than snapping.
/// Plays once; does nothing for people who have asked for less motion.
class Reveal extends StatefulWidget {
  const Reveal({required this.child, this.order = 0, super.key});

  final Widget child;

  /// Position among its siblings: each step starts 60ms after the one before, up to six.
  final int order;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  static const _step = 60;
  static const _length = 420;

  late final AnimationController _controller;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    final delay = widget.order.clamp(0, 6) * _step;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _length + delay),
    )..forward();
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / (_length + delay), 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(offset: Offset(0, 14 * (1 - _curve.value)), child: child),
      ),
    );
  }
}
