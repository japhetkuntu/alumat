import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The AlumUnion "A", drawn in [color]. For the platform's own screens only (welcome, sign-in):
/// once a community is chosen, the app shows that community's mark instead.
class BrandMark extends StatelessWidget {
  const BrandMark({this.size = 40, this.color = Colors.white, super.key});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/brand/alumunion-mark.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    semanticsLabel: 'AlumUnion',
  );
}
