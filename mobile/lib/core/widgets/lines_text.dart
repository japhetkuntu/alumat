import 'package:material_ui/material_ui.dart';

/// Text that always takes the height of [lines] lines: a short one leaves the rest open, a long one is cut with an ellipsis.
///
/// For cards that sit beside or above each other, so they end level whatever the words and the member's text size.
class LinesText extends StatelessWidget {
  const LinesText(this.text, {required this.lines, this.style, super.key});

  final String text;
  final int lines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ExcludeSemantics(
        child: Text(
          List.filled(lines, 'A').join('\n'),
          maxLines: lines,
          style: (style ?? const TextStyle()).copyWith(color: const Color(0x00000000)),
        ),
      ),
      Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: style),
    ],
  );
}
