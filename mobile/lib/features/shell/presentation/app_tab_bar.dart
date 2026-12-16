import 'dart:async';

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
/// A soft wash of the community's colour sits behind the current tab's icon and slides to the
/// next tab when it changes. An icon dips under the finger while pressed.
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
  static const _markWidth = 58.0;
  static const _markHeight = 32.0;
  static const _markTop = 7.0;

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
                      duration: still ? Duration.zero : const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      left: slot * selectedIndex + (slot - _markWidth) / 2,
                      top: _markTop,
                      width: _markWidth,
                      height: _markHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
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
    final color = on ? primary : AppColors.mutedForeground;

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
        child: Column(
          children: [
            const SizedBox(height: AppTabBar._markTop),
            SizedBox(
              height: AppTabBar._markHeight,
              child: Center(
                child: AnimatedScale(
                  scale: _pressed && !still ? 0.84 : 1,
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOut,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(on ? item.selectedIcon : item.icon, size: 24, color: color),
                      if (item.badge > 0) Positioned(top: -5, left: 14, child: _Badge(item.badge)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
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
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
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
