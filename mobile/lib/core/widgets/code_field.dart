import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A one-time code shown as a row of square boxes, one digit each.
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

class _CodeFieldState extends State<CodeField> {
  final _focus = FocusNode();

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
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = widget.controller.text;
    final primary = theme.colorScheme.primary;

    Widget box(int i) {
      final filled = i < text.length;
      final current = _focus.hasFocus && (i == text.length || (i == widget.length - 1 && filled));
      final border = widget.hasError
          ? AppColors.destructive
          : current
          ? primary
          : filled
          ? AppColors.borderEmphasis
          : AppColors.border;
      return Expanded(
        child: AspectRatio(
          aspectRatio: 0.86,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.enabled ? AppColors.surface : AppColors.muted,
              border: Border.all(color: border, width: current || widget.hasError ? 2 : 1),
            ),
            child: Center(
              child: Text(
                filled ? text[i] : '',
                style: theme.textTheme.headlineSmall?.copyWith(fontFeatures: tabularFigures),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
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
    );
  }
}
