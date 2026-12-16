import 'package:alumunion_app/app/push_gate.dart';
import 'package:alumunion_app/app/router.dart';
import 'package:alumunion_app/app/splash/splash_gate.dart';
import 'package:alumunion_app/app/update_gate.dart';
import 'package:alumunion_app/core/home_widget/home_widget.dart';
import 'package:alumunion_app/core/lock/app_lock_gate.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class AlumUnionApp extends ConsumerWidget {
  const AlumUnionApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    // Signed in, the whole app takes the institution's colour; signed out, the platform's.
    final color = session.value?.current?.institution.primaryColorHex;

    // One splash for the whole launch: while the saved session is read, and then over the app
    // while its first screen loads.
    return SplashGate(child: session.isLoading ? const SizedBox.shrink() : _app(ref, color));
  }

  Widget _app(WidgetRef ref, String? color) {
    return MaterialApp.router(
      title: 'AlumUnion',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(primaryColorHex: color),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => UpdateGate(
        child: PushGate(
          child: HomeWidgetGate(child: AppLockGate(child: child ?? const SizedBox.shrink())),
        ),
      ),
    );
  }
}
