import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A square light backing for a top-bar button that sits on a photo, so it stays visible.
final ButtonStyle onPhotoButton = IconButton.styleFrom(
  backgroundColor: AppColors.surface.withValues(alpha: 0.92),
  // Round, as the phone's own photo viewers draw it, so it reads as a control over the picture.
  shape: const CircleBorder(),
);

/// The back button for a bar that sits over a photo: it keeps a light backing so it shows on any picture.
class PhotoBackButton extends StatelessWidget {
  const PhotoBackButton({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      style: onPhotoButton,
      onPressed: () => Navigator.of(context).maybePop(),
      icon: const BackButtonIcon(),
    ),
  );
}

/// A photo that runs under the clock and battery: a soft wash of the page colour along the top, so the
/// phone's dark status icons stay readable over a dark picture.
class UnderStatusBar extends StatelessWidget {
  const UnderStatusBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top + Gap.lg,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.65, 1],
                  colors: [
                    AppColors.background.withValues(alpha: 0.88),
                    AppColors.background.withValues(alpha: 0.6),
                    AppColors.background.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
