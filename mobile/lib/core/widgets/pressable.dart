import 'package:material_ui/material_ui.dart';

/// Makes [child] give a little under the finger, like a physical button.
///
/// It only watches the pointer, so taps, ink and scrolling inside it behave as they would anyway.
class Pressable extends StatefulWidget {
  const Pressable({required this.child, this.scale = 0.975, super.key});

  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  Offset? _downAt;

  void _set(Offset? at) {
    if ((at == null) != (_downAt == null)) setState(() => _downAt = at);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (e) => _set(e.position),
      onPointerMove: (e) {
        // The finger is scrolling, not pressing.
        if (_downAt != null && (e.position - _downAt!).distance > 12) _set(null);
      },
      onPointerUp: (_) => _set(null),
      onPointerCancel: (_) => _set(null),
      child: AnimatedScale(
        scale: _downAt != null && !still ? widget.scale : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
