import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Three pieces of the app, with made-up details, settling into place one after another: a member's
/// card, an event and a message. Decorative, so screen readers skip it.
class WelcomePicture extends StatefulWidget {
  const WelcomePicture({super.key});

  @override
  State<WelcomePicture> createState() => _WelcomePictureState();
}

class _WelcomePictureState extends State<WelcomePicture> with SingleTickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _in.value = 1;
    } else if (_in.status == AnimationStatus.dismissed) {
      _in.forward();
    }
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  Widget _place({
    required double start,
    required Offset from,
    required double tilt,
    required Widget child,
  }) {
    final t = CurvedAnimation(
      parent: _in,
      curve: Interval(start, start + 0.55, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) => Opacity(
        opacity: t.value,
        child: Transform.translate(
          offset: from * (1 - t.value),
          child: Transform.rotate(angle: tilt * t.value, child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const blue = AppColors.platformPrimary;

    Widget card({required double width, required Widget child}) => Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(Corner.card),
        boxShadow: const [
          BoxShadow(color: Color(0x2E0B1F4D), blurRadius: 28, offset: Offset(0, 12)),
        ],
      ),
      child: child,
    );

    Widget tile(Widget child, {Color? color}) => Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color ?? blue.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Corner.control),
      ),
      child: child,
    );

    // A portrait from assets/brand/, or the initials until that file is added.
    Widget face(String file, Widget initials, {Color? color}) => ClipRRect(
      borderRadius: BorderRadius.circular(Corner.control),
      child: Image.asset(
        'assets/brand/$file',
        width: 46,
        height: 46,
        fit: BoxFit.cover,
        cacheWidth: 46 * MediaQuery.devicePixelRatioOf(context).ceil(),
        errorBuilder: (_, _, _) => tile(initials, color: color),
      ),
    );

    Widget lines(String title, String detail) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall, maxLines: 1),
          const SizedBox(height: 2),
          Text(detail, style: theme.textTheme.bodySmall, maxLines: 1),
        ],
      ),
    );

    return ExcludeSemantics(
      // One fixed drawing, scaled to the phone: text size settings must not push it apart.
      child: MediaQuery.withNoTextScaling(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 340,
            height: 286,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  right: 0,
                  child: _place(
                    start: 0.2,
                    from: const Offset(40, 24),
                    tilt: 0.045,
                    child: card(
                      width: 252,
                      child: Row(
                        children: [
                          tile(
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'MAR',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    height: 1,
                                    color: blue,
                                  ),
                                ),
                                Text('7', style: theme.textTheme.titleLarge?.copyWith(height: 1.1)),
                              ],
                            ),
                          ),
                          const SizedBox(width: Gap.md),
                          lines('Homecoming dinner', "You're going"),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 70,
                  left: 0,
                  child: _place(
                    start: 0,
                    from: const Offset(0, 36),
                    tilt: -0.03,
                    child: card(
                      width: 308,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              face(
                                'welcome-ama.jpg',
                                Text(
                                  'AM',
                                  style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
                                ),
                                color: blue,
                              ),
                              const SizedBox(width: Gap.md),
                              lines('Ama Mensah', 'Member since 2015'),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(Corner.small + 2),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: AppColors.success,
                                ),
                                const SizedBox(width: Gap.sm),
                                Text(
                                  '2026 dues paid',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: const Color(0xFF166534),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 208,
                  right: 4,
                  child: _place(
                    start: 0.4,
                    from: const Offset(48, 30),
                    tilt: 0.028,
                    child: card(
                      width: 266,
                      child: Row(
                        children: [
                          face(
                            'welcome-kofi.jpg',
                            Text('KB', style: theme.textTheme.titleMedium?.copyWith(color: blue)),
                          ),
                          const SizedBox(width: Gap.md),
                          lines('Kofi Boateng', 'Is that really you? 2015!'),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
