import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// The videos of a post or event, each a still with a play button that plays it in the app.
class VideoCards extends StatelessWidget {
  const VideoCards({required this.urls, this.title, super.key});

  final List<String> urls;

  /// What the player's bar says; numbered when there are several.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final videos = [
      for (final raw in urls)
        if (Uri.tryParse(raw.trim()) case final uri? when uri.host.isNotEmpty) uri,
    ];
    if (videos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, uri) in videos.indexed) ...[
          if (i > 0) const SizedBox(height: Gap.md),
          _VideoCard(
            uri: uri,
            label: videos.length == 1 ? 'Play video' : 'Play video ${i + 1} of ${videos.length}',
            title: title == null
                ? null
                : videos.length == 1
                ? title
                : '$title (${i + 1} of ${videos.length})',
          ),
        ],
      ],
    );
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.uri, required this.label, this.title});

  final Uri uri;
  final String label;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final still = videoThumbnailFor(uri);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => openLink(context, uri, title: title, kind: LinkKind.video),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (still != null)
                CachedNetworkImage(
                  imageUrl: still.toString(),
                  fit: BoxFit.cover,
                  placeholder: (_, _) => const ColoredBox(color: AppColors.foreground),
                  errorWidget: (_, _, _) => const ColoredBox(color: AppColors.foreground),
                )
              else
                const ColoredBox(color: AppColors.foreground),
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  color: Colors.black.withValues(alpha: 0.7),
                  child: const Icon(Icons.play_arrow, color: Colors.white, size: 40),
                ),
              ),
              Positioned(
                left: Gap.sm,
                bottom: Gap.sm,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.7),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 2),
                    child: Text(
                      uri.host.replaceFirst(RegExp(r'^(www\.|m\.)'), ''),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
