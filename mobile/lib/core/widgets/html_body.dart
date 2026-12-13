import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:material_ui/material_ui.dart';

/// Rich text written in the admin portal's editor (news, event descriptions), shown in the app's
/// type. Links open in the app's viewer; a picture opens full screen with the text's other pictures.
class HtmlBody extends StatelessWidget {
  const HtmlBody(this.html, {this.photosBefore = const [], this.title, super.key});

  final String html;

  /// Pictures shown above the text, such as a banner, that come first when swiping through its pictures.
  final List<String> photosBefore;

  /// What the full-screen viewer's bar says.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HtmlWidget(
      html,
      textStyle: theme.textTheme.bodyLarge,
      onTapImage: (image) {
        final tapped = image.sources.isEmpty ? null : image.sources.first.url;
        if (tapped == null) return;
        final photos = [
          ...{...photosBefore, ...htmlImageUrls(html)},
        ];
        final at = photos.indexOf(tapped);
        unawaited(
          openGallery(
            context,
            [for (final u in photos) GalleryPhoto(u)],
            initialIndex: at < 0 ? 0 : at,
            title: title,
          ),
        );
      },
      onTapUrl: (url) {
        final uri = Uri.tryParse(url);
        if (uri != null) openLink(context, uri);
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

/// The addresses of the pictures in formatted text, in order.
List<String> htmlImageUrls(String html) => [
  for (final m in RegExp(
    r"""<img[^>]*?src\s*=\s*["']([^"']+)["']""",
    caseSensitive: false,
  ).allMatches(html))
    m.group(1)!.replaceAll('&amp;', '&'),
];
