import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/pick_field.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/forum/domain/forum_models.dart';
import 'package:alumunion_app/features/forum/presentation/forum_providers.dart';
import 'package:alumunion_app/features/forum/presentation/thread_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ForumScreen extends ConsumerStatefulWidget {
  const ForumScreen({super.key});

  @override
  ConsumerState<ForumScreen> createState() => _ForumScreenState();
}

class _ForumScreenState extends ConsumerState<ForumScreen> {
  final _search = TextEditingController();
  ThreadQuery _query = const ThreadQuery();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = _query.copyWith(search: text.trim()));
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = _query.copyWith(search: ''));
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(forumCategoriesProvider)
      ..invalidate(threadListProvider(_query));
    await ref.read(threadListProvider(_query).future);
  }

  Future<void> _pickCategory(List<ForumCategory> categories) async {
    final picked = await showPickSheet(
      context,
      title: 'Category',
      options: [
        const PickOption('', 'All categories'),
        for (final c in categories) PickOption(c.id, c.name),
      ],
      selected: _query.categoryId ?? '',
    );
    if (picked == null) return;
    setState(
      () => _query = _query.copyWith(categoryId: picked.value.isEmpty ? null : picked.value),
    );
  }

  void _newThread() => context.push(Routes.forumNew, extra: _query.categoryId);

  @override
  Widget build(BuildContext context) {
    final threads = ref.watch(threadListProvider(_query));
    final categories = ref.watch(forumCategoriesProvider).value ?? const [];
    final category = categories.where((c) => c.id == _query.categoryId).firstOrNull;
    final firstName = ref.watch(sessionControllerProvider).value?.current?.member.firstName ?? '';
    final filtered =
        _query.search.isNotEmpty || _query.categoryId != null || _query.sort != ThreadSort.all;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Forum'),
        actions: [
          TextButton.icon(
            onPressed: _newThread,
            icon: const Icon(Icons.add, size: 20),
            label: const Text('New thread'),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xxl),
          children: [
            // Looks like a box to type in, as on the web: an invitation to speak.
            Panel(
              onTap: _newThread,
              padding: const EdgeInsets.all(Gap.md),
              child: Row(
                children: [
                  PersonAvatar(name: firstName.isEmpty ? 'Me' : firstName, size: 36),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      firstName.isEmpty
                          ? 'What is on your mind? Ask, share or start a conversation.'
                          : 'What is on your mind, $firstName? Ask, share or start a conversation.',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: AppColors.mutedForeground),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.md),
            TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search threads',
                prefixIcon: const Icon(Icons.search, color: AppColors.mutedForeground),
                suffixIcon: ListenableBuilder(
                  listenable: _search,
                  builder: (_, _) => _search.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: _clearSearch,
                        ),
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
            _Filters(
              query: _query,
              categoryLabel: category?.name ?? 'All categories',
              showCategory: categories.isNotEmpty,
              onCategory: () => _pickCategory(categories),
              onSort: (sort) => setState(() => _query = _query.copyWith(sort: sort)),
            ),
            const SizedBox(height: Gap.md),
            switch (threads) {
              AsyncValue(:final value?) when value.items.isEmpty =>
                filtered
                    ? const EmptyState(
                        icon: Icons.search,
                        title: 'No threads match',
                        message: 'Try another search, category or sort.',
                      )
                    : EmptyState(
                        icon: Icons.forum_outlined,
                        title: 'The forum is where members talk',
                        message: 'Ask for advice, share news or start a conversation with people from your community.',
                        action: 'Start the first thread',
                        onAction: _newThread,
                      ),
              AsyncValue(:final value?) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PanelList(
                    children: [
                      for (final t in value.items)
                        ThreadTile(thread: t, onTap: () => context.push(Routes.forumThread(t.id))),
                    ],
                  ),
                  LoadMoreFooter(
                    list: value,
                    onLoadMore: () => ref.read(threadListProvider(_query).notifier).loadMore(),
                  ),
                ],
              ),
              AsyncValue(:final error?) => ErrorState(
                error: error,
                onRetry: _refresh,
                title: "The forum couldn't load",
              ),
              _ => const SkeletonScope(
                label: 'Loading threads',
                child: PanelList(
                  children: [SkeletonRow(), SkeletonRow(), SkeletonRow(), SkeletonRow()],
                ),
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// The category picker and the sort, on one scrolling row so the first thread stays near the top.
class _Filters extends StatelessWidget {
  const _Filters({
    required this.query,
    required this.categoryLabel,
    required this.showCategory,
    required this.onCategory,
    required this.onSort,
  });

  final ThreadQuery query;
  final String categoryLabel;
  final bool showCategory;
  final VoidCallback onCategory;
  final ValueChanged<ThreadSort> onSort;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          if (showCategory) ...[
            ActionChip(
              avatar: const Icon(Icons.expand_more, size: 18),
              label: Text(categoryLabel),
              onPressed: onCategory,
              side: BorderSide(color: query.categoryId == null ? AppColors.border : primary),
            ),
            const SizedBox(width: Gap.sm),
          ],
          for (final sort in ThreadSort.values) ...[
            ChoiceChip(
              label: Text(sort.label),
              selected: query.sort == sort,
              showCheckmark: false,
              selectedColor: AppColors.foreground,
              labelStyle: TextStyle(
                color: query.sort == sort ? Colors.white : AppColors.foreground,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => onSort(sort),
            ),
            const SizedBox(width: Gap.sm),
          ],
        ],
      ),
    );
  }
}
