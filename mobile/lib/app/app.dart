import 'package:alumunion_app/app/router.dart';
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

    if (session.isLoading) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    return MaterialApp.router(
      title: 'AlumUnion',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(primaryColorHex: color),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
