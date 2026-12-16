import 'package:alumunion_app/core/lock/app_lock.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// How long the app can be away before it asks again. Long enough to copy a code from a message
/// or approve a mobile money prompt and come back.
const appLockGrace = Duration(seconds: 30);

/// The clock the lock measures time away with. Replaced in tests.
final appLockClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// Covers [child] until the person unlocks, when they have turned the app lock on and are signed
/// in. [child] stays in the tree underneath, so unlocking returns them to where they were.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> with WidgetsBindingObserver {
  /// Null until the saved choice has been read on launch.
  bool? _locked;
  bool _asking = false;
  DateTime? _leftAt;

  bool get _signedIn => ref.read(sessionControllerProvider).value?.current != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(appLockEnabledProvider, fireImmediately: true, (_, next) {
      // Only the first answer decides the launch: turning the lock on later must not lock at once.
      if (_locked != null || next.isLoading) return;
      final locked = (next.value ?? false) && _signedIn;
      _locked = locked;
      if (mounted) setState(() {});
      if (locked) _askSoon();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_asking) return;
    final now = ref.read(appLockClockProvider)();
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _leftAt ??= now;
      case AppLifecycleState.resumed:
        final left = _leftAt;
        _leftAt = null;
        if (left == null || now.difference(left) < appLockGrace) return;
        if (!(ref.read(appLockEnabledProvider).value ?? false) || !_signedIn) return;
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _locked = true);
        _askSoon();
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  // Back must not move around the screens behind the lock.
  @override
  Future<bool> didPopRoute() async => _locked ?? false;

  void _askSoon() {
    SchedulerBinding.instance.addPostFrameCallback((_) => _ask());
  }

  Future<void> _ask() async {
    if (_asking || !mounted || !(_locked ?? false)) return;
    _asking = true;
    final device = ref.read(appLockDeviceProvider);
    try {
      // A phone whose lock has since been removed has nothing to ask with.
      final ok = await device.method() == null || await device.authenticate('Unlock AlumUnion');
      if (ok && mounted) setState(() => _locked = false);
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(sessionControllerProvider).value?.current != null;
    final covered = signedIn && (_locked ?? true);
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(offstage: covered, child: widget.child),
        if (covered && _locked == null) const ColoredBox(color: AppColors.background),
        if (covered && _locked != null)
          _LockScreen(
            onUnlock: _ask,
            onSignOut: () => ref.read(sessionControllerProvider.notifier).signOutCurrent(),
          ),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({required this.onUnlock, required this.onSignOut});

  final VoidCallback onUnlock;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Gap.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.lock_outline, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: Gap.lg),
              Text(
                'AlumUnion is locked',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: Gap.sm),
              Text(
                'Unlock it the way you unlock your phone.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
              const Spacer(),
              FilledButton(onPressed: onUnlock, child: const Text('Unlock')),
              const SizedBox(height: Gap.sm),
              TextButton(onPressed: onSignOut, child: const Text('Sign out instead')),
            ],
          ),
        ),
      ),
    );
  }
}
