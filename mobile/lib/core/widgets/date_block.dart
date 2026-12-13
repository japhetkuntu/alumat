import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// An event's day at a glance: month above, day number below, like a desk calendar page.
class DateBlock extends StatelessWidget {
  const DateBlock(this.date, {this.size = 48, super.key});

  final DateTime date;
  final double size;

  @override
  Widget build(BuildContext context) {
    final local = date.toLocal();
    final primary = Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border.fromBorderSide(BorderSide(color: AppColors.borderEmphasis)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              DateFormat('MMM').format(local).toUpperCase(),
              style: TextStyle(
                fontSize: size * 0.22,
                fontWeight: FontWeight.w600,
                color: primary,
                height: 1.1,
              ),
            ),
            Text(
              '${local.day}',
              style: TextStyle(
                fontSize: size * 0.40,
                fontWeight: FontWeight.w600,
                color: AppColors.foreground,
                height: 1.1,
                fontFeatures: tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
