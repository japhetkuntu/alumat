import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/viewer/viewer_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

/// A PDF read in the app: pages one under another, pinch to zoom, and which page you are on.
class PdfScreen extends StatefulWidget {
  const PdfScreen({required this.target, super.key});

  final LinkTarget target;

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  int? _page;
  int? _pages;
  int _attempt = 0;

  String _size(int bytes) => bytes >= 1 << 20
      ? '${(bytes / (1 << 20)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).round()} KB';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.muted,
      appBar: ViewerBar(title: widget.target.title ?? 'Document', uri: widget.target.uri),
      body: Stack(
        children: [
          PdfViewer.uri(
            widget.target.uri,
            key: ValueKey(_attempt),
            params: PdfViewerParams(
              backgroundColor: AppColors.muted,
              pageDropShadow: const BoxShadow(color: Color(0x1F000000), blurRadius: 2),
              onViewerReady: (document, _) => setState(() {
                _pages = document.pages.length;
                _page ??= 1;
              }),
              onPageChanged: (page) => setState(() => _page = page),
              loadingBannerBuilder: (context, done, total) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 200,
                      child: LinearProgressIndicator(
                        value: total == null || total == 0 ? null : done / total,
                        minHeight: 3,
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    Text(
                      total == null
                          ? 'Opening the document'
                          : 'Opening ${_size(done)} of ${_size(total)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              errorBannerBuilder: (context, error, stack, ref) => ColoredBox(
                color: AppColors.background,
                child: ViewerProblem(
                  title: "This document didn't open",
                  message: 'Check your connection and try again.',
                  onRetry: () => setState(() {
                    _attempt++;
                    _pages = null;
                  }),
                ),
              ),
            ),
          ),
          if (_pages != null && _page != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: Gap.lg,
              child: SafeArea(
                child: Center(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(color: Color(0xE61E293B)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: 6),
                      child: Text(
                        'Page $_page of $_pages',
                        style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
