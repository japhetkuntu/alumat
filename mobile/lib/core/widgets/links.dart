import 'package:flutter/services.dart';

export 'package:alumunion_app/core/viewer/open_link.dart' show openLink, openSystemLink;

/// A light tap felt on success, so an action registers even before the screen changes.
void confirmHaptic() => HapticFeedback.lightImpact();
