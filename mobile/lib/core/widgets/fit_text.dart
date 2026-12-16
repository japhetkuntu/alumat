import 'package:material_ui/material_ui.dart';

/// One line that shrinks to the space it has instead of wrapping or being cut off.
///
/// For amounts of money and other figures, where "GH₵1,250,0" or a line break in the middle of a
/// number is worse than smaller type. Sentences should wrap as usual, not use this.
class FitText extends StatelessWidget {
  const FitText(this.text, {this.style, this.alignment = Alignment.centerLeft, super.key});

  final String text;
  final TextStyle? style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alignment,
    child: Text(text, style: style, maxLines: 1, softWrap: false),
  );
}

/// A figure that counts up to [value] when it appears, and from the old value to the new one
/// when it changes: a payment lands and the total visibly grows. Fits its space like [FitText].
class CountUp extends StatelessWidget {
  const CountUp(this.value, {required this.format, this.style, super.key});

  final num value;
  final String Function(num value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return FitText(format(value), style: style);
    return Semantics(
      // Read the real figure, not whichever number the animation is passing through.
      label: format(value),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) {
          // Whole steps on the way, so pennies don't flicker; the exact figure at the end.
          final shown = v == value ? value : v.floor();
          return FitText(format(shown), style: style);
        },
      ),
    );
  }
}
