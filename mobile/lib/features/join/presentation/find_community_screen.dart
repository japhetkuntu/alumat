import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/features/join/data/community_directory.dart';
import 'package:alumunion_app/features/join/presentation/join_link_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Where someone with the app but no sign-up link starts: search for their school or community
/// by name, tap it, and sign up there. Only communities that chose to be listed appear; a link
/// still works for the rest.
class FindCommunityScreen extends ConsumerStatefulWidget {
  const FindCommunityScreen({super.key});

  @override
  ConsumerState<FindCommunityScreen> createState() => _FindCommunityScreenState();
}

class _FindCommunityScreenState extends ConsumerState<FindCommunityScreen> {
  final _search = TextEditingController();
  Timer? _typing;
  String _query = '';

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), () => setState(() => _query = text.trim()));
    setState(() {}); // the clear button
  }

  void _clear() {
    _typing?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final results = ref.watch(communitySearchProvider(_query));
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xs, Gap.xl, Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Find your school or community', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: Gap.lg),
                  TextField(
                    controller: _search,
                    autocorrect: false,
                    textInputAction: TextInputAction.search,
                    onChanged: _changed,
                    decoration: InputDecoration(
                      hintText: 'Search by name',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: _clear,
                            ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: switch (results) {
                AsyncData(value: final found) when found.isNotEmpty => _Results(found),
                AsyncData() when _query.isEmpty => const _Note(
                  icon: Icons.groups_outlined,
                  title: 'Join with your sign-up link',
                  message:
                      'No communities can be searched for yet. Ask yours for its sign-up link, '
                      'then paste it here.',
                ),
                AsyncData() => _Note(
                  icon: Icons.search_off_rounded,
                  title: 'No match for “$_query”',
                  message:
                      'Try a shorter part of the name. Some communities only take people by '
                      'invitation: if yours sent you a sign-up link, use that.',
                ),
                AsyncError(:final error) => _Note(
                  icon: Icons.wifi_off_rounded,
                  title: "Couldn't search just now",
                  message: ApiException.messageFor(error),
                  action: OutlinedButton(
                    onPressed: () => ref.invalidate(communitySearchProvider(_query)),
                    child: const Text('Try again'),
                  ),
                ),
                _ => const _Loading(),
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.md),
              child: OutlinedButton.icon(
                onPressed: () => showJoinLinkSheet(context),
                icon: const Icon(Icons.link_rounded, size: 20),
                label: const Text('I have a sign-up link'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results(this.found);

  final List<InstitutionSummary> found;

  @override
  Widget build(BuildContext context) => ListView.separated(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
    itemCount: found.length,
    separatorBuilder: (_, _) => const SizedBox(height: 10),
    itemBuilder: (context, i) => Panel(
      padding: const EdgeInsets.all(Gap.md),
      onTap: () => context.push(Routes.joinLink(found[i].slug)),
      child: Row(
        children: [
          InstitutionMark(institution: found[i], size: 48),
          const SizedBox(width: Gap.md),
          Expanded(child: Text(found[i].name, style: Theme.of(context).textTheme.titleMedium)),
          const SizedBox(width: Gap.sm),
          const Icon(Icons.chevron_right, color: AppColors.mutedForeground),
        ],
      ),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => SkeletonScope(
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
      children: [
        for (var i = 0; i < 4; i++)
          const Padding(padding: EdgeInsets.only(bottom: 10), child: Skeleton(height: 72)),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: Gap.lg),
            Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: Gap.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
            ),
            if (action != null) ...[const SizedBox(height: Gap.lg), action!],
          ],
        ),
      ),
    );
  }
}
