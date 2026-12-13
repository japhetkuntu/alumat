import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:alumunion_app/features/directory/presentation/directory_providers.dart';
import 'package:alumunion_app/features/directory/presentation/member_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class DirectoryScreen extends ConsumerStatefulWidget {
  const DirectoryScreen({this.initialQuery, super.key});

  /// Set when another screen sends the member here to find someone ("Kwesi Boateng").
  final String? initialQuery;

  @override
  ConsumerState<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends ConsumerState<DirectoryScreen> {
  late final _search = TextEditingController(text: widget.initialQuery ?? '');
  late String _query = widget.initialQuery?.trim() ?? '';
  Timer? _debounce;

  @override
  void didUpdateWidget(DirectoryScreen old) {
    super.didUpdateWidget(old);
    final next = widget.initialQuery;
    if (next != null && next != old.initialQuery) {
      _search.text = next;
      setState(() => _query = next.trim());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  // Search once typing pauses, not on every key.
  void _onChanged(String text) {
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
      ..invalidate(directorySearchProvider(_query))
      ..invalidate(directorySuggestionsProvider);
    await ref.read(directorySearchProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(directorySearchProvider(_query));
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final suggestions = _query.isEmpty
        ? ref.watch(directorySuggestionsProvider).value ?? const []
        : const <DirectorySuggestion>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Directory')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.md),
            child: TextField(
              controller: _search,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: 'Search by name, company or role',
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
          ),
          Expanded(
            child: RefreshIndicator.adaptive(
              onRefresh: _refresh,
              child: switch (results) {
                AsyncValue(:final value?) => _Results(
                  list: value,
                  query: _query,
                  suggestions: suggestions,
                  settings: settings,
                  onLoadMore: () => ref.read(directorySearchProvider(_query).notifier).loadMore(),
                ),
                AsyncValue(:final error?) => ListView(
                  children: [
                    ErrorState(
                      error: error,
                      onRetry: _refresh,
                      title: "The directory couldn't load",
                    ),
                  ],
                ),
                _ => ListView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  children: const [
                    SkeletonScope(
                      label: 'Loading members',
                      child: PanelList(
                        children: [SkeletonRow(), SkeletonRow(), SkeletonRow(), SkeletonRow()],
                      ),
                    ),
                  ],
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.list,
    required this.query,
    required this.suggestions,
    required this.settings,
    required this.onLoadMore,
  });

  final PagedList<DirectoryMember> list;
  final String query;
  final List<DirectorySuggestion> suggestions;
  final CommunitySettings settings;
  final VoidCallback onLoadMore;

  String? _year(DirectoryMember m) => settings.hasGraduationYears && m.graduationYear > 0
      ? settings.yearLabel(m.graduationYear)
      : null;

  @override
  Widget build(BuildContext context) {
    if (list.items.isEmpty) {
      return ListView(
        children: [
          EmptyState(
            icon: Icons.person_search_outlined,
            title: query.isEmpty ? 'No members to show yet' : 'No one matches "$query"',
            message: query.isEmpty ? null : 'Try a first or last name, or a company.',
          ),
        ],
      );
    }
    final total = list.totalCount;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
      children: [
        if (suggestions.isNotEmpty) ...[
          const SectionHeader('People you may know'),
          PanelList(
            children: [
              for (final s in suggestions.take(5))
                MemberTile(
                  name: s.member.fullName,
                  photoUrl: s.member.profilePictureUrl,
                  line1: s.member.role ?? _year(s.member),
                  line2: s.reasons.isEmpty ? null : s.reasons.first,
                  onTap: () => context.push(Routes.member, extra: s.member),
                ),
            ],
          ),
          const SizedBox(height: Gap.xl),
        ],
        SectionHeader(
          query.isEmpty ? 'Everyone' : 'Results',
          subtitle: total == 1 ? '1 member' : '$total members',
        ),
        PanelList(
          children: [
            for (final m in list.items)
              MemberTile(
                name: m.fullName,
                photoUrl: m.profilePictureUrl,
                line1: m.role,
                line2: [?_year(m), if ((m.location ?? '').isNotEmpty) m.location!].join(' · '),
                onTap: () => context.push(Routes.member, extra: m),
              ),
          ],
        ),
        LoadMoreFooter(list: list, onLoadMore: onLoadMore),
      ],
    );
  }
}
