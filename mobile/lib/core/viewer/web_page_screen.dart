import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/viewer/open_link.dart';
import 'package:alumunion_app/core/viewer/viewer_bar.dart';
import 'package:alumunion_app/core/viewer/web_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// A web page in the app's own browser: its title and site on top, back and forward below, and the phone's back
/// gesture going back a page before it closes.
class WebPageScreen extends StatefulWidget {
  const WebPageScreen({required this.target, super.key});

  final LinkTarget target;

  @override
  State<WebPageScreen> createState() => _WebPageScreenState();
}

class _WebPageScreenState extends State<WebPageScreen> {
  late final WebViewController _web = mediaWebController();
  late Uri _current = widget.target.uri;
  String? _pageTitle;
  int _progress = 0;
  bool _loading = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_setUp());
  }

  Future<void> _setUp() async {
    await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _web.setBackgroundColor(AppColors.surface);
    await _web.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onPageStarted: (url) {
          if (!mounted) return;
          setState(() {
            _loading = true;
            _failed = false;
            _current = Uri.tryParse(url) ?? _current;
          });
        },
        onPageFinished: (_) => unawaited(_refreshState()),
        onUrlChange: (change) {
          final url = change.url;
          if (url != null && mounted) setState(() => _current = Uri.tryParse(url) ?? _current);
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame ?? true) {
            if (mounted) setState(() => _failed = true);
          }
        },
        onNavigationRequest: _onNavigation,
      ),
    );
    await _web.loadRequest(widget.target.uri);
  }

  Future<void> _refreshState() async {
    final title = await _web.getTitle();
    final back = await _web.canGoBack();
    final forward = await _web.canGoForward();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _pageTitle = (title ?? '').trim().isEmpty ? null : title!.trim();
      _canGoBack = back;
      _canGoForward = forward;
    });
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (pageInternalSchemes.contains(uri.scheme)) return NavigationDecision.navigate;
    final kind = kindOf(uri);
    if (kind == LinkKind.system) {
      // A call, an email or an app's own link: only the phone can open it, and only when the person tapped it.
      if (request.isMainFrame) openSystemLink(context, uri);
      return NavigationDecision.prevent;
    }
    // A PDF or picture the page links to opens in the app's viewer for it, which reads it better than a web view.
    if (request.isMainFrame && (kind == LinkKind.pdf || kind == LinkKind.image)) {
      openLink(context, uri, kind: kind);
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  Future<void> _back() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _reload() {
    setState(() => _failed = false);
    unawaited(_web.reload());
  }

  @override
  Widget build(BuildContext context) {
    final title = _pageTitle ?? widget.target.title ?? _current.host;
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: ViewerBar(
          title: title,
          uri: _current,
          secure: _current.scheme == 'https',
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: _loading && !_failed
                ? LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress / 100,
                    minHeight: 2,
                    backgroundColor: Colors.transparent,
                  )
                : const SizedBox(height: 2),
          ),
        ),
        body: _failed
            ? ViewerProblem(
                title: "This page didn't load",
                message: 'Check your connection and try again.',
                onRetry: _reload,
              )
            : WebViewWidget(controller: _web),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                    onPressed: _canGoBack ? () => unawaited(_web.goBack()) : null,
                  ),
                  IconButton(
                    tooltip: 'Forward',
                    icon: const Icon(Icons.arrow_forward_ios, size: 20),
                    onPressed: _canGoForward ? () => unawaited(_web.goForward()) : null,
                  ),
                  if (_loading && !_failed)
                    IconButton(
                      tooltip: 'Stop loading',
                      icon: const Icon(Icons.close, size: 22),
                      onPressed: () => unawaited(
                        _web.runJavaScript('window.stop()').then((_) => _refreshState()),
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Reload',
                      icon: const Icon(Icons.refresh, size: 22),
                      onPressed: _reload,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
