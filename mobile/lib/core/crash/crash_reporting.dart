import 'dart:async';

import 'package:sentry_flutter/sentry_flutter.dart';

/// Starts the app with crash reporting when the build was given a `SENTRY_DSN`, and without it
/// otherwise.
Future<void> runWithCrashReporting(void Function() run) async {
  const dsn = String.fromEnvironment('SENTRY_DSN');
  if (dsn.isEmpty) return run();

  await SentryFlutter.init((options) {
    options
      ..dsn = dsn
      ..environment = const String.fromEnvironment('APP_ENV', defaultValue: 'dev')
      // Nothing that says who the member is or what they were looking at.
      ..sendDefaultPii = false
      ..attachScreenshot = false
      ..enableUserInteractionBreadcrumbs = false
      ..enableAutoNativeBreadcrumbs = false
      ..enablePrintBreadcrumbs = false
      ..beforeBreadcrumb = (crumb, _) {
        // Requests and screen addresses can carry ids, searches and reset tokens.
        if (crumb == null || const {'http', 'navigation'}.contains(crumb.category)) return null;
        final message = crumb.message;
        if (message != null) crumb.message = scrubReport(message);
        crumb.data = null;
        return crumb;
      }
      ..beforeSend = (event, _) {
        event
          ..request = null
          ..user = null;
        for (final e in event.exceptions ?? const <SentryException>[]) {
          final value = e.value;
          if (value != null) e.value = scrubReport(value);
        }
        final message = event.message;
        if (message != null) event.message = SentryMessage(scrubReport(message.formatted));
        return event;
      };
  }, appRunner: run);
}

/// Takes web addresses and email addresses out of text bound for a crash report.
String scrubReport(String text) => text
    .replaceAll(RegExp(r'''https?://[^\s"'<>]+'''), '[link]')
    .replaceAll(RegExp(r'[^\s@"<>]+@[^\s@"<>]+\.[^\s@"<>,;:]+'), '[email]')
    .replaceAll(RegExp(r'(token|code)=[^\s&]+', caseSensitive: false), '[secret]');
