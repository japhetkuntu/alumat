import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/pressable.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A way into one part of the app: a rounded icon in the community's colour, with its name below.
class FeatureTile extends StatelessWidget {
  const FeatureTile({required this.icon, required this.label, required this.onTap, super.key});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      child: Pressable(
        scale: 0.92,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: Gap.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(primary.withValues(alpha: 0.11), AppColors.surface),
                    borderRadius: BorderRadius.circular(Corner.card),
                  ),
                  child: Icon(icon, size: 27, color: primary),
                ),
                const SizedBox(height: 7),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: AppColors.foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
