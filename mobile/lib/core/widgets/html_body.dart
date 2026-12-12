import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:material_ui/material_ui.dart';

/// Rich text written in the admin portal's editor (news, event descriptions), shown in the app's
/// type. Links open in the browser.
class HtmlBody extends StatelessWidget {
  const HtmlBody(this.html, {super.key});

  final String html;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HtmlWidget(
      html,
      textStyle: theme.textTheme.bodyLarge,
      onTapUrl: (url) {
        final uri = Uri.tryParse(url);
        if (uri != null) openExternal(context, uri);
        return true;
      },
      customStylesBuilder: (element) => switch (element.localName) {
        'a' => {
          'color':
              '#${(theme.colorScheme.primary.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
        },
        'h1' || 'h2' => {'font-size': '20px', 'font-weight': '600', 'line-height': '1.3'},
        'h3' || 'h4' => {'font-size': '17px', 'font-weight': '600'},
        'blockquote' => {
          'border-left':
              '3px solid #${(AppColors.borderEmphasis.toARGB32() & 0xFFFFFF).toRadixString(16)}',
          'padding-left': '12px',
          'color': '#667085',
        },
        _ => null,
      },
    );
  }
}
