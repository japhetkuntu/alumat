import 'dart:async';
import 'dart:convert';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/viewer/open_link.dart';
import 'package:alumunion_app/core/viewer/viewer_bar.dart';
import 'package:alumunion_app/core/viewer/web_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// A video played in the app: YouTube and Vimeo through their own players, video files directly. Turning the phone
/// sideways fills the screen.
class VideoScreen extends StatefulWidget {
  const VideoScreen({required this.target, super.key});

  final LinkTarget target;

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  late final WebViewController _web = mediaWebController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_setUp());
  }

  /// The address the player page is loaded under. YouTube refuses to play without a real web origin.
  static final Uri _origin = Uri.parse('https://www.youtube-nocookie.com/');

  String get _html {
    final embed = widget.target.embed;
    final src = const HtmlEscape().convert((embed ?? widget.target.uri).toString());
    final player = embed != null
        ? '<iframe src="$src" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" '
              'allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>'
        : '<video src="$src" controls autoplay playsinline></video>';
    return '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">\n'
        '<style>html,body{margin:0;height:100%;background:#000}'
        'iframe,video{position:absolute;inset:0;width:100%;height:100%;border:0;background:#000}</style>'
        '</head><body>$player</body></html>';
  }

  Future<void> _setUp() async {
    await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _web.setBackgroundColor(Colors.black);
    await _web.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onNavigationRequest: (request) {
          // Taps on the player's own links (the channel, "Watch on YouTube") stay in the app too.
          final uri = Uri.tryParse(request.url);
          if (uri == null ||
              !request.isMainFrame ||
              uri.scheme == 'about' ||
              uri.origin == _origin.origin) {
            // The player page itself, loaded under its origin.
            return NavigationDecision.navigate;
          }
          if (uri.scheme == 'https' || uri.scheme == 'http') {
            if (embedFor(uri) == widget.target.embed) return NavigationDecision.navigate;
            openLink(context, uri);
          } else {
            openSystemLink(context, uri);
          }
          return NavigationDecision.prevent;
        },
      ),
    );
    // The player needs a real web address as its origin to play.
    await _web.loadHtmlString(_html, baseUrl: _origin.toString());
  }

  @override
  Widget build(BuildContext context) {
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    final title = widget.target.title ?? 'Video';
    final player = AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          WebViewWidget(controller: _web),
          if (_loading)
            const Center(
              child: CircularProgressIndicator.adaptive(backgroundColor: Colors.white24),
            ),
        ],
      ),
    );
    if (landscape) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Center(child: player),
            SafeArea(
              child: IconButton(
                tooltip: 'Close',
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: ViewerBar(title: title, uri: widget.target.uri, dark: true),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          player,
          const Spacer(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
              child: Row(
                children: [
                  const Icon(Icons.screen_rotation, size: 16, color: Colors.white54),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      'Turn your phone sideways to fill the screen.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white54),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
