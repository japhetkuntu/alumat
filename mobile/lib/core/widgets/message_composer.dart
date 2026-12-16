import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The box a member writes a message or reply in. Only this box listens to the typing: the screen
/// around it does not rebuild on each key.
class MessageComposer extends StatelessWidget {
  const MessageComposer({
    required this.controller,
    required this.hint,
    required this.sendTooltip,
    required this.onSend,
    this.focusNode,
    this.maxLength,
    this.busy = false,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final String sendTooltip;
  final VoidCallback onSend;
  final int? maxLength;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    OutlineInputBorder edge(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(26),
      borderSide: BorderSide(color: color),
    );
    return ColoredBox(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.sm, Gap.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  minLines: 1,
                  maxLines: 6,
                  maxLength: maxLength,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: hint,
                    counterText: '',
                    filled: true,
                    fillColor: AppColors.muted,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    border: edge(Colors.transparent),
                    enabledBorder: edge(Colors.transparent),
                    focusedBorder: edge(theme.colorScheme.primary.withValues(alpha: 0.45)),
                  ),
                ),
              ),
              const SizedBox(width: Gap.xs),
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, value, _) {
                  final ready = value.text.trim().isNotEmpty && !busy;
                  final left = maxLength == null ? null : maxLength! - value.text.length;
                  final still = MediaQuery.disableAnimationsOf(context);
                  final time = Duration(milliseconds: still ? 0 : 180);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Said only when the end is near.
                      if (left != null && left <= 200)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '$left',
                            semanticsLabel: '$left characters left',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: left < 20 ? AppColors.destructive : AppColors.mutedForeground,
                              fontFeatures: tabularFigures,
                            ),
                          ),
                        ),
                      AnimatedScale(
                        scale: ready || busy ? 1 : 0.88,
                        duration: time,
                        curve: Curves.easeOutBack,
                        child: IconButton(
                          tooltip: sendTooltip,
                          onPressed: ready ? onSend : null,
                          style: IconButton.styleFrom(
                            shape: const CircleBorder(),
                            fixedSize: const Size.square(48),
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            disabledBackgroundColor: AppColors.muted,
                            disabledForegroundColor: AppColors.mutedForeground,
                            animationDuration: time,
                          ),
                          icon: busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.arrow_upward_rounded),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
