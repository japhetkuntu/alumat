import 'package:material_ui/material_ui.dart';

/// Holds the tabs' pages, all kept alive, and fades the new one in when the tab changes.
class TabFade extends StatefulWidget {
  const TabFade({required this.index, required this.children, super.key});

  final int index;
  final List<Widget> children;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final Animation<double> _opacity = Tween<double>(begin: 0, end: 1).animate(_curve);
  late final Animation<double> _scale = Tween<double>(begin: 0.985, end: 1).animate(_curve);

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: ScaleTransition(
      scale: _scale,
      child: IndexedStack(
        index: widget.index,
        children: [
          for (var i = 0; i < widget.children.length; i++)
            TickerMode(enabled: i == widget.index, child: widget.children[i]),
        ],
      ),
    ),
  );
}
