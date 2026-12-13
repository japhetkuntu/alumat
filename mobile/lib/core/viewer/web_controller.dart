import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

/// A web view that plays video in place, not in the phone's own full-screen player, and starts it without a second tap.
WebViewController mediaWebController() {
  final params = WebViewPlatform.instance is WebKitWebViewPlatform
      ? WebKitWebViewControllerCreationParams(
          allowsInlineMediaPlayback: true,
          mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
        )
      : const PlatformWebViewControllerCreationParams();
  final controller = WebViewController.fromPlatformCreationParams(params);
  final platform = controller.platform;
  if (platform is AndroidWebViewController && defaultTargetPlatform == TargetPlatform.android) {
    platform.setMediaPlaybackRequiresUserGesture(false).ignore();
  }
  if (platform is WebKitWebViewController) {
    // A long press would offer Safari's preview, whose "Open Link" leaves the app.
    platform.setAllowsLinkPreview(false).ignore();
    // Swiping from the edge goes back a page, as in Safari.
    platform.setAllowsBackForwardNavigationGestures(true).ignore();
  }
  return controller;
}
