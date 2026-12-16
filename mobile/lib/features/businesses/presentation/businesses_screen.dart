import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/businesses/presentation/business_widgets.dart';
import 'package:alumunion_app/features/businesses/presentation/businesses_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Businesses members run, to find and support. Each member may list one of their own.
class BusinessesScreen extends ConsumerStatefulWidget {
  const BusinessesScreen({super.key});

  @override
  ConsumerState<BusinessesScreen> createState() => _BusinessesScreenState();
}

class _BusinessesScreenState extends ConsumerState<BusinessesScreen> {
  final _search = TextEditingController();
  String _query = '';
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
      if (mounted) setState(() => _query = text.trim());
    });
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(businessListProvider(_query))
      ..invalidate(myBusinessProvider);
    await ref.read(businessListProvider(_query).future);
  }

  void _openMine() => context.push(Routes.myBusiness);

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(businessListProvider(_query));
    final hasOwn = ref.watch(myBusinessProvider).value != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Businesses'),
        actions: [
          TextButton(onPressed: _openMine, child: Text(hasOwn ? 'Your business' : 'List yours')),
          const SizedBox(width: Gap.xs),
        ],
      ),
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
                hintText: 'Search by business name',
                prefixIcon: const Icon(Icons.search, color: AppColors.mutedForeground),
                suffixIcon: ListenableBuilder(
                  listenable: _search,
                  builder: (_, _) => _search.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: _clear,
                        ),
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
            switch (list) {
              AsyncValue(:final value?) when value.items.isEmpty =>
                _query.isNotEmpty
                    ? EmptyState(
                        scene: Scene.search,
                        title: 'No businesses match',
                        message: 'Try another name.',
                        action: 'Clear search',
                        onAction: _clear,
                      )
                    : EmptyState(
                        scene: Scene.businesses,
                        steps: const [
                          'Add what you sell or offer, and how to reach you',
                          'Your institution checks the listing',
                          'Members find you here and get in touch',
                        ],
                        title: 'No businesses yet',
                        message: 'Members list the businesses they run here, so others can find and support them.',
                        action: hasOwn ? null : 'List your business',
                        onAction: hasOwn ? null : _openMine,
                      ),
              AsyncValue(:final value?) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PanelList(
                    children: [
                      for (final b in value.items)
                        BusinessTile(business: b, onTap: () => context.push(Routes.business(b.id))),
                    ],
                  ),
                  LoadMoreFooter(
                    list: value,
                    onLoadMore: () => ref.read(businessListProvider(_query).notifier).loadMore(),
                  ),
                ],
              ),
              AsyncValue(:final error?) => ErrorState(
                error: error,
                onRetry: _refresh,
                title: "Businesses couldn't load",
              ),
              _ => const LoadingState(Loading.businesses),
            },
          ],
        ),
      ),
    );
  }
}
