import 'dart:async';

import 'package:alumunion_app/app/splash/launch_preload.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/widgets/brand_mark.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Shows the AlumUnion splash over the app while the first screen gets ready.
///
/// The app is built underneath from the first frame it can be, so its data loads behind the
/// splash. The splash lifts once it has had [minimum] on screen and the first screen's data has
/// arrived (or failed), and never stays longer than [maximum]: a slow network shows the app's own
/// loading states instead.
class SplashGate extends ConsumerStatefulWidget {
  const SplashGate({required this.child, super.key});

  final Widget child;

  static const minimum = Duration(milliseconds: 1100);
  static const maximum = Duration(milliseconds: 2600);

  @override
  ConsumerState<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends ConsumerState<SplashGate> with TickerProviderStateMixin {
  // An animation rather than timers, so it stops with the app when it goes to the background.
  late final _clock = AnimationController(vsync: this, duration: SplashGate.maximum);
  late final _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final LaunchPreload _preload = LaunchPreload(ref, onChanged: _check);
  bool _done = false;
  bool _facesAsked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The welcome screen's portraits, decoded while the splash is up so they don't pop in after
    // it. The size must match what WelcomePicture asks for, or it decodes them again.
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context);
    if (_facesAsked || ratio == null) return;
    _facesAsked = true;
    for (final file in const ['welcome-ama.jpg', 'welcome-kofi.jpg']) {
      unawaited(
        precacheImage(
          ResizeImage(AssetImage('assets/brand/$file'), width: 46 * ratio.ceil()),
          context,
          onError: (_, _) {},
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _clock
      ..addListener(_check)
      ..forward();
    _exit.addStatusListener((status) {
      if (status.isCompleted) setState(() => _done = true);
    });
    ref.listenManual(sessionControllerProvider, (_, session) {
      if (!session.isLoading) {
        _preload.start(signedIn: session.value?.isSignedIn ?? false);
      }
    }, fireImmediately: true);
  }

  void _check() {
    if (_done || _exit.isAnimating || _exit.isCompleted) return;
    if (ref.read(sessionControllerProvider).isLoading) return;
    final shown = SplashGate.maximum * _clock.value;
    if ((shown >= SplashGate.minimum && _preload.ready) || _clock.isCompleted) {
      _clock.stop();
      _exit.forward();
      // Lets the app's own animations start as it comes into view.
      setState(() {});
    }
  }

  @override
  void dispose() {
    _preload.dispose();
    _clock.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final revealing = _done || _exit.isAnimating || _exit.isCompleted;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TickerMode(enabled: revealing, child: widget.child),
          if (!_done)
            AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: _Splash(clock: _clock, exit: _exit),
            ),
        ],
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.clock, required this.exit});

  final Animation<double> clock;
  final Animation<double> exit;

  /// The same blue and mark size as the native launch screens, so the hand-over can't be seen.
  static const blue = Color(0xFF2563EB);
  static const markSize = 112.0;

  /// How far [clock] has got through the window [fromMs]..[toMs], eased.
  double _at(int fromMs, int toMs, [Curve curve = Curves.easeOutCubic]) {
    final ms = clock.value * SplashGate.maximum.inMilliseconds;
    return curve.transform(((ms - fromMs) / (toMs - fromMs)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: AnimatedBuilder(
        animation: Listenable.merge([clock, exit]),
        builder: (context, _) {
          final out = Curves.easeInCubic.transform(exit.value);
          final lift = still ? 1.0 : _at(150, 800);
          final words = still ? 1.0 : _at(380, 900);
          final line = still ? 1.0 : _at(600, 1150);
          return Opacity(
            opacity: 1 - out,
            child: ColoredBox(
              color: blue,
              child: Transform.scale(
                scale: still ? 1 : 1 + out * 0.08,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.translate(
                      offset: Offset(0, -34 * lift),
                      child: const BrandMark(size: markSize),
                    ),
                    Transform.translate(
                      offset: Offset(0, 58 + 14 * (1 - words)),
                      child: Opacity(
                        opacity: words,
                        child: const Text(
                          'AlumUnion',
                          style: TextStyle(
                            fontFamily: 'IBMPlexSans',
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                            color: Colors.white,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, 98 + 10 * (1 - line)),
                      child: Opacity(
                        opacity: line * 0.78,
                        child: const Text(
                          'Stay close to your people',
                          style: TextStyle(
                            fontFamily: 'IBMPlexSans',
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
