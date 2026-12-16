import 'dart:async';

import 'package:alumunion_app/core/viewer/file_screen.dart';
import 'package:alumunion_app/core/viewer/image_screen.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/viewer/pdf_screen.dart';
import 'package:alumunion_app/core/viewer/video_screen.dart';
import 'package:alumunion_app/core/viewer/web_page_screen.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// The screen that shows a link inside the app. Tests swap it for a stand-in, since web views and PDFs need a phone.
final linkViewerProvider = Provider<Widget Function(LinkTarget target)>((ref) => viewerFor);

/// The app's own viewer for each kind of link.
Widget viewerFor(LinkTarget target) => switch (target.kind) {
  LinkKind.pdf => PdfScreen(target: target),
  LinkKind.image => ImageScreen(target: target),
  LinkKind.video => VideoScreen(target: target),
  // The iPhone shows Word, Excel and PowerPoint files itself; Android's web view cannot.
  LinkKind.file when defaultTargetPlatform != TargetPlatform.iOS => FileScreen(target: target),
  _ => WebPageScreen(target: target),
};

/// Shows a link without leaving the app: web pages, PDFs, pictures and videos each open in the app's own viewer.
/// Only a phone number, an email address or another app's link goes to the phone's own app, since nothing else can
/// open it.
void openLink(BuildContext context, Uri uri, {String? title, LinkKind? kind}) {
  final target = LinkTarget(_withScheme(uri), kind: kind, title: title);
  if (target.kind == LinkKind.system) {
    openSystemLink(context, target.uri);
    return;
  }
  final build = ProviderScope.containerOf(context, listen: false).read(linkViewerProvider);
  Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => build(target)));
}

/// Calls, emails, texts and links meant for another app (a bank's, say). Tells the member if nothing can open it.
void openSystemLink(BuildContext context, Uri uri) => unawaited(_openSystem(context, uri));

Future<void> _openSystem(BuildContext context, Uri uri) async {
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: ToastContent.error("Couldn't open that on this phone.")),
    );
  }
}

/// "example.com/page" as the web does it: https.
Uri _withScheme(Uri uri) {
  if (uri.hasScheme) return uri;
  return Uri.tryParse('https://${uri.toString().replaceFirst(RegExp('^/+'), '')}') ?? uri;
}
