import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:material_ui/material_ui.dart';

/// A picture someone linked to, full screen: the gallery with one photo, and the site it came from under the title.
class ImageScreen extends StatelessWidget {
  const ImageScreen({required this.target, super.key});

  final LinkTarget target;

  @override
  Widget build(BuildContext context) => GalleryScreen(
    photos: [GalleryPhoto(target.uri.toString())],
    title: target.title ?? 'Picture',
    source: target.uri,
  );
}
