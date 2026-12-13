import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// The top of every viewer: close, what is showing and where it comes from, and the actions.
class ViewerBar extends StatelessWidget implements PreferredSizeWidget {
  const ViewerBar({
    required this.title,
    required this.uri,
    this.subtitle,
    this.dark = false,
    this.secure,
    this.actions = const [],
    this.bottom,
    super.key,
  });

  final String title;
  final Uri uri;

  /// What shows under the title in place of the site's name, such as "3 of 12" in a gallery.
  final String? subtitle;
  final bool dark;

  /// Whether the page came over https; null leaves the lock out.
  final bool? secure;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = dark ? Colors.white : AppColors.foreground;
    final muted = dark ? Colors.white70 : AppColors.mutedForeground;
    return AppBar(
      backgroundColor: dark ? Colors.black : AppColors.surface,
      foregroundColor: fg,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      titleSpacing: 0,
      leading: IconButton(
        tooltip: 'Close',
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(color: fg),
          ),
          Row(
            children: [
              if (secure != null) ...[
                Icon(secure! ? Icons.lock_outline : Icons.lock_open, size: 12, color: muted),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: Text(
                  subtitle ?? uri.host.replaceFirst(RegExp(r'^www\.'), ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: muted),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        ...actions,
        ShareLinkButton(uri: uri, title: title),
        const SizedBox(width: Gap.xs),
      ],
      bottom: bottom,
    );
  }
}

/// Shares the link through the phone's share sheet (send to a friend, save to notes).
class ShareLinkButton extends StatelessWidget {
  const ShareLinkButton({required this.uri, this.title, super.key});

  final Uri uri;
  final String? title;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Share',
    icon: Icon(Theme.of(context).platform == TargetPlatform.iOS ? Icons.ios_share : Icons.share),
    onPressed: () {
      final box = context.findRenderObject() as RenderBox?;
      SharePlus.instance
          .share(
            ShareParams(
              uri: uri,
              subject: title,
              sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
            ),
          )
          .ignore();
    },
  );
}

/// A calm message in place of something that would not load, with a way to try again.
class ViewerProblem extends StatelessWidget {
  const ViewerProblem({
    required this.title,
    required this.message,
    this.onRetry,
    this.dark = false,
    super.key,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Gap.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: dark ? Colors.white70 : AppColors.mutedForeground,
            ),
            const SizedBox(height: Gap.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(color: dark ? Colors.white : null),
            ),
            const SizedBox(height: Gap.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: dark ? Colors.white70 : AppColors.mutedForeground,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: Gap.lg),
              OutlinedButton(
                onPressed: onRetry,
                style: dark
                    ? OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      )
                    : null,
                child: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
