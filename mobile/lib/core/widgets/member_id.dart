import 'dart:async';

import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A member number of any length. A short one shows at full size; a longer one shrinks to stay on
/// one line; a very long one wraps, so it is always readable in full and never pushes anything
/// else off the screen. Tapping it copies it.
class MemberIdText extends StatelessWidget {
  const MemberIdText(this.value, {required this.style, this.minSize = 13, super.key});

  final String value;
  final TextStyle style;
  final double minSize;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    HapticFeedback.lightImpact().ignore();
    await Clipboard.setData(ClipboardData(text: value));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: ToastContent('Member number copied')));
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    hint: 'Copies the member number',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(_copy(context)),
      child: LayoutBuilder(
        builder: (context, box) {
          final base = DefaultTextStyle.of(context).style.merge(style);
          final full = base.fontSize ?? 16;
          final icon = full * 0.85 + 6;
          final painter = TextPainter(
            text: TextSpan(text: value, style: base),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final room = box.maxWidth - icon;
          final fit = painter.width <= room ? full : full * room / painter.width * 0.98;
          painter.dispose();
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(value, style: style.copyWith(fontSize: fit < minSize ? minSize : fit)),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.copy_rounded,
                size: full * 0.85,
                color: base.color?.withValues(alpha: 0.6),
              ),
            ],
          );
        },
      ),
    ),
  );
}
