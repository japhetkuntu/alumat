import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/feature_tile.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The four places members go most, one tap from Home. Which four depends on what the community
/// has switched on.
class QuickActions extends StatelessWidget {
  const QuickActions({required this.settings, super.key});

  final CommunitySettings settings;

  @override
  Widget build(BuildContext context) {
    final all = [
      (Feature.directory, Icons.people_alt_rounded, 'People', Routes.directory),
      (Feature.communities, Icons.groups_rounded, 'Groups', Routes.communities),
      (Feature.forum, Icons.forum_rounded, 'Forum', Routes.forum),
      (Feature.jobs, Icons.work_rounded, 'Jobs', Routes.jobs),
      (Feature.photoAlbums, Icons.photo_library_rounded, 'Photos', Routes.albums),
      (Feature.store, Icons.storefront_rounded, 'Shop', Routes.store),
      (Feature.mentorship, Icons.school_rounded, 'Mentors', Routes.mentorship),
    ];
    final shown = all.where((a) => settings.has(a.$1)).take(4).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      // Two to a row once text is large, so a label is never broken mid-word.
      child: LayoutBuilder(
        builder: (context, box) {
          final across = MediaQuery.textScalerOf(context).scale(10) > 13 ? 2 : shown.length;
          return Wrap(
            runSpacing: Gap.md,
            children: [
              for (final (_, icon, label, route) in shown)
                SizedBox(
                  width: (box.maxWidth / across).floorToDouble(),
                  child: FeatureTile(icon: icon, label: label, onTap: () => context.push(route)),
                ),
            ],
          );
        },
      ),
    );
  }
}
