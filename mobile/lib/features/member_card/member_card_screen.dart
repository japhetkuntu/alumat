import 'dart:async';
import 'dart:math' as math;

import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// The signed code behind the QR. The server makes it good for ten minutes.
final FutureProvider<String> memberCardTokenProvider = FutureProvider.autoDispose<String>(
  (ref) => ref
      .watch(memberApiProvider)
      .get('membercard/token', (d) => (d! as Map<String, dynamic>)['token'] as String),
  retry: (_, _) => null,
);

/// How the phone is being held, as gravity along its x and y axes. Overridden in tests.
final StreamProvider<Offset> phoneTiltProvider = StreamProvider.autoDispose<Offset>(
  (ref) =>
      accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval)
          .map((e) => Offset(e.x, e.y)),
  retry: (_, _) => null,
);

/// The member's card, full screen: something to show at a gate, and to show off.
class MemberCardScreen extends ConsumerStatefulWidget {
  const MemberCardScreen({super.key});

  @override
  ConsumerState<MemberCardScreen> createState() => _MemberCardScreenState();
}

class _MemberCardScreenState extends ConsumerState<MemberCardScreen> {
  late final Timer _renew;
  late final AppLifecycleListener _lifecycle;

  /// Tilt in radians: dx turns the card left and right, dy tips it towards and away.
  Offset _tilt = Offset.zero;
  Offset? _rest;

  @override
  void initState() {
    super.initState();
    void renew() => ref.invalidate(memberCardTokenProvider);
    // Well inside the code's ten minutes, so what is on screen always scans.
    _renew = Timer.periodic(const Duration(minutes: 4), (_) => renew());
    _lifecycle = AppLifecycleListener(onResume: renew);
  }

  @override
  void dispose() {
    _renew.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _onGravity(Offset g) {
    // However they are holding the phone when the card opens is "flat".
    final rest = _rest ??= g;
    double angle(double v) => (v / 9.8 * 0.9).clamp(-0.32, 0.32);
    final target = Offset(angle(g.dx - rest.dx), angle(g.dy - rest.dy));
    setState(() => _tilt = Offset.lerp(_tilt, target, 0.25)!);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    if (!still) {
      ref.listen(phoneTiltProvider, (_, next) {
        if (next.value case final g?) _onGravity(g);
      });
    }
    final session = ref.watch(sessionControllerProvider).value?.current;
    final profile = ref.watch(myProfileProvider).value;
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final token = ref.watch(memberCardTokenProvider);
    final scheme = Theme.of(context).colorScheme;
    if (session == null || profile == null) return const Scaffold();

    final backdrop = Color.lerp(scheme.primary, Colors.black, 0.78)!;
    return Scaffold(
      backgroundColor: backdrop,
      appBar: AppBar(
        backgroundColor: backdrop,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: const Text('Member card', style: TextStyle(color: Colors.white)),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: still ? 0 : 1, end: 0),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (context, entering, child) => Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0011)
                    ..rotateY(_tilt.dx - entering * math.pi / 2)
                    ..rotateX(_tilt.dy),
                  child: child,
                ),
                child: _Card(
                  institutionMark: InstitutionMark(institution: session.institution, size: 40),
                  community: session.institution.name,
                  profile: profile,
                  year:
                      settings.hasGraduationYears &&
                          profile.graduationYear != null &&
                          profile.graduationYear! > 0
                      ? settings.yearLabel(profile.graduationYear!)
                      : null,
                  sheen: _tilt,
                  code: switch (token) {
                    AsyncValue(:final value?) => _QrCode(
                      ref
                          .read(appConfigProvider)
                          .institutionWebUrl(session.institution.slug, 'verify-member#$value')
                          .toString(),
                    ),
                    AsyncValue(:final error?) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: Gap.md),
                      child: ErrorState(
                        error: error,
                        title: "Your code couldn't load",
                        onRetry: () => ref.invalidate(memberCardTokenProvider),
                      ),
                    ),
                    _ => const SizedBox.square(
                      dimension: 196,
                      child: Center(child: CircularProgressIndicator.adaptive()),
                    ),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.institutionMark,
    required this.community,
    required this.profile,
    required this.year,
    required this.sheen,
    required this.code,
  });

  final Widget institutionMark;
  final String community;
  final MemberProfile profile;
  final String? year;
  final Offset sheen;
  final Widget code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onPrimary;
    final soft = on.withValues(alpha: 0.78);
    final line = [?year, if ((profile.program ?? '').isNotEmpty) profile.program!].join(' · ');
    final number = profile.memberNumber ?? '';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: on.withValues(alpha: 0.16)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 40,
            offset: Offset(-sheen.dx * 50, 20 + sheen.dy * 40),
          ),
        ],
      ),
      // The light that slides over the card as it turns, like a laminated pass under a lamp.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment(-1.6 + sheen.dx * 6, -1.2 + sheen.dy * 4),
          end: Alignment(1.6 + sheen.dx * 6, 1.2 + sheen.dy * 4),
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.13),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.32, 0.5, 0.68],
        ),
      ),
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        children: [
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: on.withValues(alpha: 0.5), width: 1.5),
                  borderRadius: BorderRadius.circular(Corner.small + 3),
                ),
                child: Padding(padding: const EdgeInsets.all(2), child: institutionMark),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Text(
                  community,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(color: on),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.xl),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: on.withValues(alpha: 0.5), width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: PersonAvatar(
                name: profile.fullName,
                photoUrl: profile.profilePictureUrl,
                size: 96,
              ),
            ),
          ),
          const SizedBox(height: Gap.md),
          Text(
            profile.fullName,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(color: on),
          ),
          if (line.isNotEmpty) ...[
            const SizedBox(height: Gap.xs),
            Text(
              line,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: soft),
            ),
          ],
          if (number.isNotEmpty) ...[
            const SizedBox(height: Gap.sm),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                number,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: on,
                  letterSpacing: 1.2,
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
          ],
          const SizedBox(height: Gap.xl),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(Corner.card),
            ),
            child: Padding(padding: const EdgeInsets.all(14), child: code),
          ),
          const SizedBox(height: Gap.md),
          Text(
            'Scan with any phone camera to check this membership',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: soft),
          ),
        ],
      ),
    );
  }
}

class _QrCode extends StatelessWidget {
  const _QrCode(this.data);

  final String data;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'QR code for your membership',
    child: CustomPaint(size: const Size.square(196), painter: _QrPainter(data)),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data) : image = QrImage(QrCode(payload: QrPayload.fromString(data)));

  final String data;
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final n = image.moduleCount;
    final cell = size.width / n;
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < n; row++) {
      for (var col = 0; col < n; col++) {
        if (image.isDark(row, col)) {
          // A hair over one cell, or rounding leaves white seams that confuse scanners.
          canvas.drawRect(Rect.fromLTWH(col * cell, row * cell, cell + 0.3, cell + 0.3), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
