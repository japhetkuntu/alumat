import 'dart:async';

import 'package:alumunion_app/core/api/connection.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// A slim bar that appears while there is no connection, and says so for a moment when it's back.
class ConnectionBanner extends ConsumerStatefulWidget {
  const ConnectionBanner({super.key});

  @override
  ConsumerState<ConnectionBanner> createState() => _ConnectionBannerState();
}

class _ConnectionBannerState extends ConsumerState<ConnectionBanner> {
  Timer? _timer;
  bool _justBack = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionProvider, (was, online) {
      _timer?.cancel();
      setState(() => _justBack = online && was == false);
      if (_justBack) {
        _timer = Timer(const Duration(milliseconds: 2600), () {
          if (mounted) setState(() => _justBack = false);
        });
      }
    });
    final online = ref.watch(connectionProvider);
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 280);

    final Widget child;
    if (!online) {
      child = const _Bar(
        key: ValueKey('offline'),
        color: AppColors.foreground,
        icon: Icons.wifi_off_rounded,
        text: 'No internet connection',
      );
    } else if (_justBack) {
      child = const _Bar(
        key: ValueKey('back'),
        color: AppColors.success,
        icon: Icons.wifi_rounded,
        text: 'Back online',
      );
    } else {
      child = const SizedBox(width: double.infinity);
    }

    return AnimatedSize(
      duration: duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(duration: duration, child: child),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.color, required this.icon, required this.text, super.key});

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: Colors.white),
            const SizedBox(width: Gap.sm),
            Flexible(
              child: Text(
                text,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
