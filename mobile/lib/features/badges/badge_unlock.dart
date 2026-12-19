import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/badges/badge_medal.dart';
import 'package:alumunion_app/features/badges/badges.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// A badge newer than this is worth interrupting for. Older ones are just on the badges page.
const _newsFor = Duration(days: 7);

/// Sits in the signed-in frame and shows the unlock moment when a badge has been earned that this
/// phone hasn't celebrated yet. It waits until [quiet]: a tab's first page, not the middle of a
/// payment or a message.
class BadgeWatcher extends ConsumerStatefulWidget {
  const BadgeWatcher({required this.quiet, required this.child, super.key});

  final bool quiet;
  final Widget child;

  @override
  ConsumerState<BadgeWatcher> createState() => _BadgeWatcherState();
}

class _BadgeWatcherState extends ConsumerState<BadgeWatcher> {
  late final AppLifecycleListener _life;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: () => ref.invalidate(myBadgesProvider));
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _check(List<EarnedBadge> badges) async {
    if (_checking || badges.isEmpty) return;
    final current = ref.read(sessionControllerProvider).value?.current;
    if (current == null) return;
    final owner = '${current.institution.id}:${current.member.id}';
    _checking = true;
    try {
      final store = ref.read(seenBadgesProvider);
      final seen = await store.read(owner);
      final fresh = [
        for (final b in badges)
          if (!seen.contains(b.id)) b,
      ];
      if (fresh.isEmpty || !mounted || !widget.quiet) return;
      // Remembered before it is shown: better to miss one party than to repeat it on every launch.
      await store.write(owner, {...seen, for (final b in fresh) b.id});
      final news = [
        for (final b in fresh)
          if (DateTime.now().difference(b.earnedAt) < _newsFor) b,
      ];
      if (news.isEmpty || !mounted) return;
      await showBadgeUnlock(context, news.first, more: news.length - 1);
    } on Object catch (e) {
      // A phone that can't remember what it showed doesn't show it.
      debugPrint('Badge celebration skipped: $e');
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Not while it reloads: just after switching community, the value is still the badges from
    // the community being left, and they would be celebrated as this one's.
    final loaded = ref.watch(myBadgesProvider);
    final badges = loaded.isLoading ? null : loaded.value;
    if (widget.quiet && badges != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_check(badges));
      });
    }
    return widget.child;
  }
}

/// The moment itself: the medal turns over into view with light coming off it.
Future<void> showBadgeUnlock(BuildContext context, EarnedBadge badge, {int more = 0}) {
  HapticFeedback.heavyImpact().ignore();
  return showGeneralDialog<void>(
    context: context,
    // Nearly solid: the home screen's white cards showed through 90% and crossed the text.
    barrierColor: const Color(0xF70B1220),
    barrierDismissible: true,
    barrierLabel: 'Close',
    transitionDuration: const Duration(milliseconds: 280),
    transitionBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, _) => _Unlock(badge: badge, more: more),
  );
}

class _Unlock extends ConsumerStatefulWidget {
  const _Unlock({required this.badge, required this.more});

  final EarnedBadge badge;
  final int more;

  @override
  ConsumerState<_Unlock> createState() => _UnlockState();
}

class _UnlockState extends ConsumerState<_Unlock> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200));
  final GlobalKey<State<StatefulWidget>> _picture = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward().ignore();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _at(double from, double to, Curve curve) =>
      curve.transform(((_c.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = badgeKind(widget.badge.type);
    return SafeArea(
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                children: [
                  AnimatedBuilder(
                    animation: _c,
                    builder: (context, child) {
                      final turn = _at(0, 0.22, Curves.easeOutBack);
                      return SizedBox(
                        height: 260,
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            CustomPaint(
                              size: const Size.square(340),
                              painter: _Rays(
                                kind.colors.$1,
                                turn: _c.value * 0.9,
                                strength: _at(0.08, 0.3, Curves.easeOut),
                              ),
                            ),
                            Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0014)
                                ..rotateY((1 - turn) * math.pi / 2),
                              child: Transform.scale(scale: 0.6 + 0.4 * turn, child: child),
                            ),
                          ],
                        ),
                      );
                    },
                    child: BadgeMedal(kind, size: 196),
                  ),
                  const SizedBox(height: Gap.lg),
                  Text(
                    'You earned a badge',
                    style: theme.textTheme.labelLarge?.copyWith(color: kind.colors.$1),
                  ),
                  const SizedBox(height: Gap.sm),
                  Text(
                    kind.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: Gap.sm),
                  Text(
                    kind.earned,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                  if (widget.more > 0) ...[
                    const SizedBox(height: Gap.md),
                    Text(
                      widget.more == 1
                          ? 'And one more is waiting in your badges.'
                          : 'And ${widget.more} more are waiting in your badges.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                  const SizedBox(height: Gap.xl),
                  // Laid out off to the side of what is seen: this is the picture that gets shared.
                  SizedBox(
                    height: 0,
                    child: OverflowBox(
                      maxHeight: 420,
                      alignment: Alignment.topCenter,
                      child: Transform.translate(
                        offset: const Offset(10000, 0),
                        child: RepaintBoundary(key: _picture, child: BadgePicture(kind)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: ShareBadgeButton(kind: kind, picture: _picture, onDark: true),
                  ),
                  const SizedBox(height: Gap.sm),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(120, 48),
                    ),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rays extends CustomPainter {
  const _Rays(this.color, {required this.turn, required this.strength});

  final Color color;
  final double turn;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final paint = Paint()
      ..shader = ui.Gradient.radial(c, r, [
        color.withValues(alpha: 0.34 * strength),
        color.withValues(alpha: 0),
      ]);
    const rays = 14;
    for (var i = 0; i < rays; i++) {
      final a = turn + i / rays * 2 * math.pi;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(c.dx + math.cos(a - 0.09) * r, c.dy + math.sin(a - 0.09) * r)
          ..lineTo(c.dx + math.cos(a + 0.09) * r, c.dy + math.sin(a + 0.09) * r)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Rays old) => old.turn != turn || old.strength != strength;
}

/// A badge as a picture to post: the medal, its name, whose it is and where.
class BadgePicture extends ConsumerWidget {
  const BadgePicture(this.kind, {super.key});

  final BadgeKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(sessionControllerProvider).value?.current;
    final theme = Theme.of(context);
    final name = current == null ? '' : '${current.member.firstName} ${current.member.lastName}';
    return Container(
      width: 320,
      padding: const EdgeInsets.fromLTRB(Gap.xl, 40, Gap.xl, Gap.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFF172033), Color.lerp(kind.colors.$2, Colors.black, 0.55)!],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BadgeMedal(kind, size: 176),
          const SizedBox(height: Gap.xl),
          Text(
            kind.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: Gap.sm),
          Text(
            name.trim(),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(color: kind.colors.$1),
          ),
          if (current != null) ...[
            const SizedBox(height: Gap.xs),
            Text(
              current.institution.name,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shares what [picture] has drawn, as an image with a line of text.
class ShareBadgeButton extends StatefulWidget {
  const ShareBadgeButton({
    required this.kind,
    required this.picture,
    this.onDark = false,
    super.key,
  });

  final BadgeKind kind;
  final GlobalKey picture;
  final bool onDark;

  @override
  State<ShareBadgeButton> createState() => _ShareBadgeButtonState();
}

class _ShareBadgeButtonState extends State<ShareBadgeButton> {
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final box = context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    try {
      final boundary = widget.picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/badge-${widget.kind.type}.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: 'I just earned the ${widget.kind.title} badge.',
          sharePositionOrigin: origin,
        ),
      );
    } on Object catch (e) {
      debugPrint('Badge share failed: $e');
      messenger?.showSnackBar(
        const SnackBar(content: ToastContent.error("That couldn't be shared. Please try again.")),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FilledButton.icon(
      onPressed: _busy ? null : _share,
      style: widget.onDark
          ? FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.foreground,
            )
          : null,
      icon: Icon(theme.platform == TargetPlatform.iOS ? Icons.ios_share : Icons.share, size: 19),
      label: const Text('Show it off'),
    );
  }
}
