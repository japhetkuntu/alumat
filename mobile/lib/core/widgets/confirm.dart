import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Asks before doing something, in a card that springs up over the dimmed screen: what will happen
/// marked by [icon], then the two answers as full-width buttons. True only if the member pressed
/// [confirm]; tapping outside or going back is a no.
///
/// [destructive] is for things that take something away. [safeFirst] makes the way out the
/// prominent button, for questions the member didn't go looking for ("Discard your changes?").
Future<bool> askToConfirm(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String confirm,
  String cancel = 'Cancel',
  bool destructive = false,
  bool safeFirst = false,
}) async {
  HapticFeedback.selectionClick().ignore();
  final still = MediaQuery.disableAnimationsOf(context);
  final sure = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x800F172A),
    transitionDuration: Duration(milliseconds: still ? 0 : 320),
    transitionBuilder: (context, animation, _, child) {
      final leaving = animation.status == AnimationStatus.reverse;
      final t = (leaving ? Curves.easeIn : Curves.easeOutBack).transform(animation.value);
      return Opacity(
        opacity: Curves.easeOut.transform(animation.value),
        child: Transform.translate(
          offset: Offset(0, 28 * (1 - t)),
          child: Transform.scale(scale: 0.92 + 0.08 * t, child: child),
        ),
      );
    },
    pageBuilder: (context, _, _) => ConfirmCard(
      icon: icon,
      title: title,
      message: message,
      confirm: confirm,
      cancel: cancel,
      destructive: destructive,
      safeFirst: safeFirst,
    ),
  );
  return sure ?? false;
}

class ConfirmCard extends StatelessWidget {
  const ConfirmCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.confirm,
    required this.cancel,
    required this.destructive,
    required this.safeFirst,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String confirm;
  final String cancel;
  final bool destructive;
  final bool safeFirst;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final tone = destructive ? AppColors.destructive : primary;
    final onTone = destructive ? Colors.white : theme.colorScheme.onPrimary;
    const size = Size.fromHeight(52);

    ButtonStyle filled(Color bg, Color fg) =>
        FilledButton.styleFrom(backgroundColor: bg, foregroundColor: fg, minimumSize: size);

    void answer({required bool yes}) {
      if (yes && destructive) HapticFeedback.mediumImpact().ignore();
      Navigator.pop(context, yes);
    }

    final yes = FilledButton(
      onPressed: () => answer(yes: true),
      style: safeFirst ? filled(tone.withValues(alpha: 0.10), tone) : filled(tone, onTone),
      child: Text(confirm, textAlign: TextAlign.center),
    );
    final no = FilledButton(
      onPressed: () => answer(yes: false),
      style: safeFirst
          ? filled(primary, theme.colorScheme.onPrimary)
          : filled(AppColors.muted, AppColors.foreground),
      child: Text(cancel, textAlign: TextAlign.center),
    );

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(Corner.sheet),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: title,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, 28, Gap.xl, Gap.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 84,
                          height: 84,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tone.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: tone.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, size: 30, color: tone),
                          ),
                        ),
                      ),
                      const SizedBox(height: Gap.lg),
                      Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                      const SizedBox(height: Gap.sm),
                      Text(
                        message,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.mutedForeground,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: Gap.xl),
                      if (safeFirst) no else yes,
                      const SizedBox(height: Gap.sm + 2),
                      if (safeFirst) yes else no,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
