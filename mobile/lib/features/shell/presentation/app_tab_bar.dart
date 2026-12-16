import 'dart:math' as math;

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// One entry in the [AppTabBar].
class AppTabItem {
  const AppTabItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badge = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// How many things are waiting behind this tab; 0 shows nothing.
  final int badge;
}

/// The app's bottom tab bar: a pill floating above the bottom of the screen.
///
/// A solid capsule of the community's colour sits behind the current tab, and stretches across as
/// it travels to another. A member can tap a tab, or slide a thumb along the bar and let go on one.
class AppTabBar extends StatefulWidget {
  const AppTabBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<AppTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _height = 66.0;
  static const _inset = 5.0;

  @override
  State<AppTabBar> createState() => _AppTabBarState();
}

class _AppTabBarState extends State<AppTabBar> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );

  /// The capsule's two edges, in tabs from the left, where the current move began and where it ends.
  late double _fromLeft = widget.selectedIndex.toDouble();
  late double _fromRight = _fromLeft;
  late double _to = _fromLeft;

  /// Where the thumb has the capsule, while it is sliding.
  double? _drag;

  @override
  void didUpdateWidget(AppTabBar old) {
    super.didUpdateWidget(old);
    if (widget.selectedIndex != old.selectedIndex) _goTo(widget.selectedIndex.toDouble());
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  (double, double) _edges() {
    final drag = _drag;
    if (drag != null) return (drag, drag);
    final t = _move.value;
    // The edge in front sets off first and the one behind catches up: that is the stretch.
    final lead = const Interval(0, 0.72, curve: Curves.easeOutCubic).transform(t);
    final trail = const Interval(0.22, 1, curve: Curves.easeInOutCubic).transform(t);
    final rightwards = _to >= (_fromLeft + _fromRight) / 2;
    return (
      _fromLeft + (_to - _fromLeft) * (rightwards ? trail : lead),
      _fromRight + (_to - _fromRight) * (rightwards ? lead : trail),
    );
  }

  void _goTo(double index) {
    final (left, right) = _edges();
    _drag = null;
    _fromLeft = left;
    _fromRight = right;
    _to = index;
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0).ignore();
    }
  }

  void _slide(double x, double slot) {
    final next = (x / slot - 0.5).clamp(0.0, widget.items.length - 1.0);
    if ((_drag ?? _to).round() != next.round()) HapticFeedback.selectionClick().ignore();
    setState(() => _drag = next);
  }

  void _letGo() {
    final drag = _drag;
    if (drag == null) return;
    final target = drag.round();
    // Back to the current tab first. If the move is allowed, the new selection carries it on from
    // here; if not (unsaved work the member chose to keep), this is already right.
    setState(() => _goTo(widget.selectedIndex.toDouble()));
    if (target != widget.selectedIndex) {
      _fromLeft = _fromRight = drag;
      widget.onSelected(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final safe = MediaQuery.paddingOf(context).bottom;
    final items = widget.items;
    return ColoredBox(
      color: AppColors.background,
      child: Padding(
        // On phones with a home indicator the pill sits down into that space, as the system's own bars do.
        padding: EdgeInsets.fromLTRB(14, 6, 14, math.max(safe - 10, 10)),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppTabBar._height / 2),
                border: Border.all(color: AppColors.borderSubtle),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.09),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: SizedBox(
                height: AppTabBar._height,
                child: LayoutBuilder(
                  builder: (context, box) {
                    const inset = AppTabBar._inset;
                    final slot = (box.maxWidth - 2 * inset) / items.length;
                    return GestureDetector(
                      onHorizontalDragStart: (d) => _slide(d.localPosition.dx - inset, slot),
                      onHorizontalDragUpdate: (d) => _slide(d.localPosition.dx - inset, slot),
                      onHorizontalDragEnd: (_) => _letGo(),
                      onHorizontalDragCancel: _letGo,
                      child: Padding(
                        padding: const EdgeInsets.all(inset),
                        child: AnimatedBuilder(
                          animation: _move,
                          builder: (context, _) {
                            final (left, right) = _edges();
                            return Stack(
                              children: [
                                Positioned(
                                  left: slot * left,
                                  width: slot * (right - left + 1),
                                  top: 0,
                                  bottom: 0,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: primary,
                                      borderRadius: BorderRadius.circular(AppTabBar._height / 2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: primary.withValues(alpha: 0.32),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    for (var i = 0; i < items.length; i++)
                                      Expanded(
                                        child: _TabButton(
                                          item: items[i],
                                          selected: i == widget.selectedIndex,
                                          // How much of the capsule is over this tab, for its colour.
                                          lit: (math.min(right + 1, i + 1.0) - math.max(left, i))
                                              .clamp(0.0, 1.0),
                                          onTap: () => widget.onSelected(i),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatefulWidget {
  const _TabButton({
    required this.item,
    required this.selected,
    required this.lit,
    required this.onTap,
  });

  final AppTabItem item;
  final bool selected;
  final double lit;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _pressed = false;

  void _press(bool value) => setState(() => _pressed = value);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final item = widget.item;
    final lit = widget.lit;
    final color = Color.lerp(AppColors.foreground.withValues(alpha: 0.72), scheme.onPrimary, lit)!;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: item.badge > 0 ? '${item.label}, ${item.badge} waiting' : item.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: () {
          HapticFeedback.selectionClick().ignore();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed && !still ? 0.88 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Transform.scale(
                scale: 1 + 0.1 * lit,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(lit > 0.5 ? item.selectedIcon : item.icon, size: 25, color: color),
                    if (item.badge > 0) Positioned(top: -5, left: 15, child: _Badge(item.badge)),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    // The bar has a fixed height; large system text is capped to fit it.
                    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.2,
                      fontWeight: lit > 0.5 ? FontWeight.w600 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.destructive,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.surface, width: 2),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      textScaler: TextScaler.noScaling,
      style: const TextStyle(
        fontSize: 10,
        height: 1.1,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        fontFeatures: tabularFigures,
      ),
    ),
  );
}
