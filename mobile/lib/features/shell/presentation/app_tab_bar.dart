import 'dart:async';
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

/// The app's bottom tab bar.
///
/// A soft tile of the community's colour sits behind the current tab's icon and label, and slides
/// to the next tab when it changes. A tab dips under the finger while pressed, and its icon pops
/// when it becomes the current one.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<AppTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _height = 60.0;
  static const _markInset = 4.0;
  static const _markTop = 4.0;
  static const double _markHeight = _height - 2 * _markTop;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final still = MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: _height,
            child: LayoutBuilder(
              builder: (context, box) {
                final slot = box.maxWidth / items.length;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: still ? Duration.zero : const Duration(milliseconds: 360),
                      curve: Curves.easeOutCubic,
                      left: slot * selectedIndex + _markInset,
                      top: _markTop,
                      width: slot - 2 * _markInset,
                      height: _markHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(18),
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
                              selected: i == selectedIndex,
                              onTap: () => onSelected(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatefulWidget {
  const _TabButton({required this.item, required this.selected, required this.onTap});

  final AppTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _pressed = false;

  void _press(bool value) => setState(() => _pressed = value);

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final still = MediaQuery.disableAnimationsOf(context);
    final item = widget.item;
    final on = widget.selected;
    final color = on ? primary : AppColors.foreground.withValues(alpha: 0.82);

    return Semantics(
      button: true,
      selected: on,
      label: item.badge > 0 ? '${item.label}, ${item.badge} waiting' : item.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed && !still ? 0.9 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: on ? 1 : 0),
                duration: still ? Duration.zero : const Duration(milliseconds: 360),
                builder: (_, t, child) => Transform.scale(
                  // Up and back down on the way in; nothing on the way out.
                  scale: on ? 1 + 0.14 * math.sin(t * math.pi) : 1,
                  child: child,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(on ? item.selectedIcon : item.icon, size: 27, color: color),
                    if (item.badge > 0) Positioned(top: -5, left: 16, child: _Badge(item.badge)),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppTabBar._markInset + 3),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    // The bar has a fixed height; large system text is capped to fit it.
                    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.2,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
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
