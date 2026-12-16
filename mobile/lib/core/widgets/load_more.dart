import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The end of a paged list: asks for the next page as soon as it scrolls into view, shows a small
/// spinner while it loads, and offers a retry if it failed.
class LoadMoreFooter extends StatefulWidget {
  const LoadMoreFooter({required this.list, required this.onLoadMore, super.key});

  final PagedList<Object?> list;
  final VoidCallback onLoadMore;

  @override
  State<LoadMoreFooter> createState() => _LoadMoreFooterState();
}

class _LoadMoreFooterState extends State<LoadMoreFooter> {
  @override
  void initState() {
    super.initState();
    _maybeLoad();
  }

  @override
  void didUpdateWidget(LoadMoreFooter old) {
    super.didUpdateWidget(old);
    _maybeLoad();
  }

  void _maybeLoad() {
    final list = widget.list;
    if (list.hasMore && !list.loadingMore && list.loadMoreError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onLoadMore();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    if (list.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          children: [
            Text(
              ApiException.messageFor(list.loadMoreError!),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            TextButton(onPressed: widget.onLoadMore, child: const Text('Load more')),
          ],
        ),
      );
    }
    if (!list.hasMore) return const SizedBox(height: Gap.xl);
    return Padding(
      padding: const EdgeInsets.all(Gap.xl),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator.adaptive(strokeWidth: 2),
          ),
          const SizedBox(width: Gap.md),
          Text('Loading more', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
