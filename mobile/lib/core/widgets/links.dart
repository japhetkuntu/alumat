import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [uri] outside the app (browser, maps, mail, phone). Tells the member if nothing can.
void openExternal(BuildContext context, Uri uri) => unawaited(_open(context, uri));

Future<void> _open(BuildContext context, Uri uri) async {
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text("Couldn't open that on this phone.")));
  }
}

/// A light tap felt on success, so an action registers even before the screen changes.
void confirmHaptic() => HapticFeedback.lightImpact();
