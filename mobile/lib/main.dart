import 'dart:async';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/crash/crash_reporting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  unawaited(
    runWithCrashReporting(() {
      WidgetsFlutterBinding.ensureInitialized();
      runApp(const ProviderScope(child: AlumUnionApp()));
    }),
  );
}
