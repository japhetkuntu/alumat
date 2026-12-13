import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/news/presentation/news_providers.dart';
import 'package:alumunion_app/features/news/presentation/news_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class NewsScreen extends ConsumerWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(newsListProvider);
    Future<void> refresh() async {
      ref.invalidate(newsListProvider);
      await ref.read(newsListProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('News')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (news) {
          AsyncValue(:final value?) when value.items.isEmpty => ListView(
            children: const [
              EmptyState(
                icon: Icons.article_outlined,
                title: 'No news yet',
                message: 'Announcements from your community show here.',
              ),
            ],
          ),
          AsyncValue(:final value?) => ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, 0),
            children: [
              PanelList(
                children: [
                  for (final post in value.items)
                    NewsTile(post: post, onTap: () => context.push(Routes.newsPost(post.id))),
                ],
              ),
              LoadMoreFooter(
                list: value,
                onLoadMore: () => ref.read(newsListProvider.notifier).loadMore(),
              ),
            ],
          ),
          AsyncValue(:final error?) => ListView(
            children: [ErrorState(error: error, onRetry: refresh, title: "News couldn't load")],
          ),
          _ => ListView(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xs),
            physics: const NeverScrollableScrollPhysics(),
            children: const [
              SkeletonScope(
                label: 'Loading news',
                child: PanelList(
                  children: [
                    SkeletonRow(leadingSize: 0),
                    SkeletonRow(leadingSize: 0),
                    SkeletonRow(leadingSize: 0),
                  ],
                ),
              ),
            ],
          ),
        },
      ),
    );
  }
}
