import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/resources/domain/resource_models.dart';
import 'package:alumunion_app/features/resources/presentation/resource_tile.dart';
import 'package:alumunion_app/features/resources/presentation/resources_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ResourcesScreen extends ConsumerStatefulWidget {
  const ResourcesScreen({super.key});

  @override
  ConsumerState<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends ConsumerState<ResourcesScreen> {
  final _search = TextEditingController();
  ResourceQuery _query = const ResourceQuery();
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

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = const ResourceQuery());
  }

  Future<void> _refresh() async {
    ref.invalidate(resourceListProvider(_query));
    await ref.read(resourceListProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    final resources = ref.watch(resourceListProvider(_query));
    return Scaffold(
      appBar: AppBar(title: const Text('Resources')),
      body: RefreshIndicator.adaptive(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xxl),
          children: [
            TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search guides, files and links',
                prefixIcon: const Icon(Icons.search, color: AppColors.mutedForeground),
                suffixIcon: ListenableBuilder(
                  listenable: _search,
                  builder: (_, _) => _search.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _debounce?.cancel();
                            _search.clear();
                            setState(() => _query = _query.copyWith(search: ''));
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
            _CategoryChips(
              selected: _query.category,
              onSelected: (c) => setState(() => _query = _query.copyWith(category: c)),
            ),
            const SizedBox(height: Gap.md),
            switch (resources) {
              AsyncValue(:final value?) when value.items.isEmpty =>
                _query.isFiltered
                    ? EmptyState(
                        icon: Icons.search,
                        title: 'Nothing matches',
                        message: 'Try another search or category.',
                        action: 'Clear filters',
                        onAction: _clear,
                      )
                    : const EmptyState(
                        icon: Icons.folder_open_outlined,
                        title: 'A shared library for members',
                        message: 'Your institution collects guides, templates, talks and useful links here. Nothing has been added yet.',
                      ),
              AsyncValue(:final value?) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PanelList(
                    children: [
                      for (final r in value.items)
                        ResourceTile(resource: r, onTap: () => context.push(Routes.resource(r.id))),
                    ],
                  ),
                  LoadMoreFooter(
                    list: value,
                    onLoadMore: () => ref.read(resourceListProvider(_query).notifier).loadMore(),
                  ),
                ],
              ),
              AsyncValue(:final error?) => ErrorState(
                error: error,
                onRetry: _refresh,
                title: "Resources couldn't load",
              ),
              _ => const SkeletonScope(
                label: 'Loading resources',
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

/// "All" and each category, on one scrolling row.
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.selected, required this.onSelected});

  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, String? value) => Padding(
      padding: const EdgeInsets.only(right: Gap.sm),
      child: ChoiceChip(
        label: Text(label),
        selected: selected == value,
        showCheckmark: false,
        selectedColor: AppColors.foreground,
        labelStyle: TextStyle(
          color: selected == value ? Colors.white : AppColors.foreground,
          fontWeight: FontWeight.w600,
        ),
        onSelected: (_) => onSelected(value),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(children: [chip('All', null), for (final c in resourceCategories) chip(c, c)]),
    );
  }
}
