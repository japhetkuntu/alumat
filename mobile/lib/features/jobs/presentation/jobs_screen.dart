import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/jobs/domain/job_models.dart';
import 'package:alumunion_app/features/jobs/presentation/job_tile.dart';
import 'package:alumunion_app/features/jobs/presentation/jobs_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class JobsScreen extends ConsumerStatefulWidget {
  const JobsScreen({super.key});

  @override
  ConsumerState<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends ConsumerState<JobsScreen> {
  final _search = TextEditingController();
  JobQuery _query = const JobQuery();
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
    setState(() => _query = const JobQuery());
  }

  Future<void> _refresh() async {
    ref.invalidate(jobListProvider(_query));
    await ref.read(jobListProvider(_query).future);
  }

  void _suggest() => context.push(Routes.jobsSuggest);

  @override
  Widget build(BuildContext context) {
    final jobs = ref.watch(jobListProvider(_query));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jobs'),
        actions: [
          TextButton.icon(
            onPressed: _suggest,
            icon: const Icon(Icons.add, size: 20),
            label: const Text('Suggest'),
          ),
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
                hintText: 'Search by title, company or place',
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
            _TypeChips(
              selected: _query.type,
              onSelected: (type) => setState(() => _query = _query.copyWith(type: type)),
            ),
            const SizedBox(height: Gap.md),
            switch (jobs) {
              AsyncValue(:final value?) when value.items.isEmpty =>
                _query.isFiltered
                    ? EmptyState(
                        icon: Icons.search,
                        title: 'No jobs match',
                        message: 'Try another search or type.',
                        action: 'Clear filters',
                        onAction: _clear,
                      )
                    : EmptyState(
                        icon: Icons.work_outline,
                        title: 'A job board from your own network',
                        message: 'Members and your institution post roles and referrals here, so leads come from people you trust. Nothing is open right now.',
                        action: 'Suggest an opportunity',
                        onAction: _suggest,
                      ),
              AsyncValue(:final value?) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PanelList(
                    children: [
                      for (final j in value.items)
                        JobTile(job: j, onTap: () => context.push(Routes.job(j.id))),
                    ],
                  ),
                  LoadMoreFooter(
                    list: value,
                    onLoadMore: () => ref.read(jobListProvider(_query).notifier).loadMore(),
                  ),
                ],
              ),
              AsyncValue(:final error?) => ErrorState(
                error: error,
                onRetry: _refresh,
                title: "Jobs couldn't load",
              ),
              _ => const SkeletonScope(
                label: 'Loading jobs',
                child: PanelList(
                  children: [
                    SkeletonRow(leadingSize: 0),
                    SkeletonRow(leadingSize: 0),
                    SkeletonRow(leadingSize: 0),
                    SkeletonRow(leadingSize: 0),
                  ],
                ),
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// "All" and each kind of opening, on one scrolling row.
class _TypeChips extends StatelessWidget {
  const _TypeChips({required this.selected, required this.onSelected});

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
      child: Row(children: [chip('All', null), for (final t in jobTypes) chip(t, t)]),
    );
  }
}
