import 'dart:async';

import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The amount a fundraiser will be paid, shown large. Tapping it opens the keypad.
class AmountField extends StatelessWidget {
  const AmountField({
    required this.label,
    required this.amount,
    required this.onChanged,
    super.key,
  });

  final String label;
  final double amount;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = amount > 0 ? Format.moneyWhole(amount) : 'GH₵0';
    return Semantics(
      button: true,
      label: '$label, $shown',
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corner.card),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final chosen = await showModalBottomSheet<double>(
              context: context,
              useRootNavigator: true,
              showDragHandle: true,
              isScrollControlled: true,
              builder: (_) => const _KeypadSheet(),
            );
            if (chosen != null) onChanged(chosen);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.xl),
            child: Column(
              children: [
                SizedBox(
                  height: 58,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      shown,
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontSize: 48,
                        fontWeight: FontWeight.w600,
                        color: amount > 0 ? AppColors.foreground : AppColors.mutedForeground,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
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

class _KeypadSheet extends StatefulWidget {
  const _KeypadSheet();

  @override
  State<_KeypadSheet> createState() => _KeypadSheetState();
}

class _KeypadSheetState extends State<_KeypadSheet> {
  static const _back = '⌫';
  String _typed = '';

  void _press(String key) {
    var next = _typed;
    if (key == _back) {
      if (next.isNotEmpty) next = next.substring(0, next.length - 1);
    } else if (key == '.') {
      if (!next.contains('.')) next = next.isEmpty ? '0.' : '$next.';
    } else {
      next = next == '0' ? key : next + key;
      if (!RegExp(r'^\d{1,9}(\.\d{0,2})?$').hasMatch(next)) return;
    }
    unawaited(HapticFeedback.selectionClick());
    setState(() => _typed = next);
  }

  /// What has been typed, with thousands grouped and any half-typed pesewas left as they are.
  String get _display {
    if (_typed.isEmpty) return 'GH₵0';
    final parts = _typed.split('.');
    final whole = parts.first.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
    return 'GH₵$whole${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amount = double.tryParse(_typed) ?? 0;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'How much would you like to give?',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: Gap.sm),
            SizedBox(
              height: 72,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _display,
                  key: const ValueKey('keypad-amount'),
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontSize: 56,
                    fontWeight: FontWeight.w600,
                    color: _typed.isEmpty ? AppColors.mutedForeground : AppColors.foreground,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['.', '0', _back],
            ])
              Row(
                children: [
                  for (final key in row)
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: switch (key) {
                          _back => 'Delete',
                          '.' => 'Decimal point',
                          _ => key,
                        },
                        excludeSemantics: true,
                        child: InkResponse(
                          onTap: () => _press(key),
                          onLongPress: key == _back ? () => setState(() => _typed = '') : null,
                          radius: 44,
                          child: SizedBox(
                            height: 64,
                            child: Center(
                              child: key == _back
                                  ? const Icon(Icons.backspace_outlined, size: 26)
                                  : Text(
                                      key,
                                      style: theme.textTheme.headlineMedium?.copyWith(
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: Gap.md),
            FilledButton(
              onPressed: amount > 0 ? () => Navigator.pop(context, amount) : null,
              child: const Text('Use this amount'),
            ),
          ],
        ),
      ),
    );
  }
}
