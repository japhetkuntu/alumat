import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/viewer/viewer_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// A Word, Excel or other file this phone cannot show inside the app: says so plainly and offers to save or send it.
class FileScreen extends StatelessWidget {
  const FileScreen({required this.target, super.key});

  final LinkTarget target;

  String get _name {
    final last = target.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    return last == null ? 'This file' : Uri.decodeComponent(last);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: ViewerBar(title: target.title ?? _name, uri: target.uri),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.page),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.insert_drive_file_outlined,
                size: 48,
                color: AppColors.mutedForeground,
              ),
              const SizedBox(height: Gap.md),
              Text(_name, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
              const SizedBox(height: Gap.xs),
              Text(
                "This kind of file can't be shown in the app on this phone. Save it to your files or send it to "
                'an app that opens it.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
              const SizedBox(height: Gap.lg),
              Builder(
                builder: (context) => FilledButton.icon(
                  onPressed: () {
                    final box = context.findRenderObject() as RenderBox?;
                    SharePlus.instance
                        .share(
                          ShareParams(
                            uri: target.uri,
                            subject: target.title,
                            sharePositionOrigin: box == null
                                ? null
                                : box.localToGlobal(Offset.zero) & box.size,
                          ),
                        )
                        .ignore();
                  },
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Save or send'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
