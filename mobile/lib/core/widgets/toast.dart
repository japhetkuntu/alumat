import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// What goes inside every snack bar: a mark for whether it worked, then the words.
class ToastContent extends StatelessWidget {
  const ToastContent(this.text, {super.key}) : error = false;
  const ToastContent.error(this.text, {super.key}) : error = true;

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: error ? AppColors.destructive : AppColors.success,
          shape: BoxShape.circle,
        ),
        child: Icon(
          error ? Icons.priority_high_rounded : Icons.check_rounded,
          size: 19,
          color: Colors.white,
        ),
      ),
      const SizedBox(width: Gap.md),
      Expanded(child: Text(text)),
    ],
  );
}
