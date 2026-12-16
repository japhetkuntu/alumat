import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A phone-style segmented control: a soft track with a raised white pill under the chosen
/// option, which slides to the next one when it changes.
///
/// Options share the width equally. With [slotWidth] each gets that width instead, for a row
/// that may be wider than the screen (wrap it in a horizontal scroll view).
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs({
    required this.options,
    required this.selected,
    required this.onChanged,
    this.slotWidth,
    super.key,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final double? slotWidth;

  static const _inset = 3.0;
  static const _height = 40.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final index = options.indexWhere((o) => o.$1 == selected).clamp(0, options.length - 1);

    Widget segment(int i) {
      final on = i == index;
      final child = Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on
              ? null
              : () {
                  unawaited(HapticFeedback.selectionClick());
                  onChanged(options[i].$1);
                },
          child: SizedBox(
            height: _height,
            width: slotWidth,
            child: Center(
              child: Text(
                options[i].$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? AppColors.foreground : AppColors.mutedForeground,
                ),
              ),
            ),
          ),
        ),
      );
      return slotWidth == null ? Expanded(child: child) : child;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.foreground.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(Corner.control),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: LayoutBuilder(
          builder: (context, box) {
            final slot = slotWidth ?? box.maxWidth / options.length;
            return SizedBox(
              height: _height,
              width: slotWidth == null ? null : slot * options.length,
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    left: slot * index,
                    width: slot,
                    top: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(Corner.control - _inset),
                        boxShadow: const [
                          BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1)),
                        ],
                      ),
                    ),
                  ),
                  Row(children: [for (var i = 0; i < options.length; i++) segment(i)]),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
