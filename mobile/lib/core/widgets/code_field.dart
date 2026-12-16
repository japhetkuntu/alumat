import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A one-time code shown as a row of boxes, one digit each. A digit pops in as it lands, and the
/// row shakes when the code turns out to be wrong.
///
/// Underneath is one ordinary text field, invisible, stretched over the boxes: so typing,
/// pasting, the keyboard's suggested code from Messages or Mail, and screen readers all work as
/// they do on any text field. The boxes only draw what it holds.
class CodeField extends StatefulWidget {
  const CodeField({
    required this.controller,
    this.length = 6,
    this.onCompleted,
    this.hasError = false,
    this.enabled = true,
    super.key,
  });

  final TextEditingController controller;
  final int length;
  final ValueChanged<String>? onCompleted;
  final bool hasError;
  final bool enabled;

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> with SingleTickerProviderStateMixin {
  final _focus = FocusNode();
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _focus.addListener(_changed);
  }

  @override
  void didUpdateWidget(CodeField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (widget.hasError && !old.hasError) {
      unawaited(HapticFeedback.heavyImpact());
      if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// Left and right three times, dying away.
  double _offset(double t) {
    final wave = (t * 6) % 2;
    final side = wave < 1 ? (wave * 2 - 1) : (3 - wave * 2);
    return t == 0 || t == 1 ? 0 : side * 9 * (1 - t);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = widget.controller.text;
    final primary = theme.colorScheme.primary;
    final still = MediaQuery.disableAnimationsOf(context);

    Widget box(int i) {
      final filled = i < text.length;
      final current = _focus.hasFocus && (i == text.length || (i == widget.length - 1 && filled));
      final border = widget.hasError
          ? AppColors.destructive
          : current
          ? primary
          : Colors.transparent;
      return Expanded(
        child: AspectRatio(
          aspectRatio: 0.82,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: !widget.enabled
                  ? AppColors.muted
                  : filled
                  ? Color.alphaBlend(primary.withValues(alpha: 0.07), AppColors.surface)
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(Corner.control),
              border: Border.all(color: border, width: 2),
            ),
            child: Center(
              child: AnimatedSwitcher(
                duration: still ? Duration.zero : const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Text(
                  filled ? text[i] : '',
                  key: ValueKey(filled ? text[i] : ''),
                  style: theme.textTheme.headlineSmall?.copyWith(fontFeatures: tabularFigures),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) =>
          Transform.translate(offset: Offset(_offset(_shake.value), 0), child: child),
      child: Stack(
        children: [
          Row(
            children: [
              for (var i = 0; i < widget.length; i++) ...[
                if (i > 0) const SizedBox(width: Gap.sm),
                box(i),
              ],
            ],
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              alwaysIncludeSemantics: true,
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                autofocus: true,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                showCursor: false,
                enableInteractiveSelection: false,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(widget.length),
                ],
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  semanticCounterText: '',
                  counterText: '',
                  labelText: 'Code',
                ),
                onChanged: (value) {
                  if (value.length == widget.length) widget.onCompleted?.call(value);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
