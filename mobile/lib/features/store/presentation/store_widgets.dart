import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The bar along the bottom of a shop screen that holds its main button.
class BottomBar extends StatelessWidget {
  const BottomBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(padding: const EdgeInsets.all(Gap.page - 4), child: child),
    ),
  );
}

/// Minus, the number, plus. [max] is null when there is no limit.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    required this.value,
    required this.onChanged,
    required this.label,
    this.max,
    this.min = 1,
    super.key,
  });

  final int value;
  final int? max;
  final int min;
  final String label;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget box(IconData icon, String tip, VoidCallback? onTap) => SizedBox.square(
      dimension: 44,
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(side: BorderSide(color: AppColors.borderEmphasis)),
        child: IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          style: IconButton.styleFrom(shape: const RoundedRectangleBorder()),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        box(
          Icons.remove,
          value <= min && min == 0 ? 'Remove $label' : 'One fewer $label',
          value > min ? () => onChanged(value - 1) : null,
        ),
        Container(
          height: 44,
          constraints: const BoxConstraints(minWidth: 40),
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            border: Border.symmetric(horizontal: BorderSide(color: AppColors.borderEmphasis)),
          ),
          child: Semantics(
            liveRegion: true,
            label: 'Quantity $value',
            excludeSemantics: true,
            child: Text(
              '$value',
              style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
            ),
          ),
        ),
        box(
          Icons.add,
          'One more $label',
          max == null || value < max! ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

/// One choice of an option, such as a size. Struck through when nothing in stock has it.
class OptionButton extends StatelessWidget {
  const OptionButton({
    required this.label,
    required this.selected,
    required this.available,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final bool available;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      enabled: available,
      label: available ? label : '$label, sold out',
      excludeSemantics: true,
      child: Material(
        color: selected ? primary : AppColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? primary : AppColors.borderEmphasis),
        ),
        child: InkWell(
          onTap: available ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 52, minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: selected
                        ? foregroundOn(primary)
                        : available
                        ? AppColors.foreground
                        : AppColors.mutedForeground,
                    decoration: available ? null : TextDecoration.lineThrough,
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
