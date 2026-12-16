import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/widgets/connection_banner.dart';
import 'package:alumunion_app/core/widgets/discard_guard.dart';
import 'package:alumunion_app/features/badges/badge_unlock.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Tab {
  const _Tab(this.path, this.label, this.icon, this.selectedIcon, [this.feature]);

  /// The tab's own address. Tapping it goes there, dropping any page opened on top.
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// The feature the community must have switched on for this tab to show.
  final Feature? feature;
}

const _tabs = [
  _Tab(Routes.home, 'Home', Icons.home_outlined, Icons.home_rounded),
  _Tab(
    Routes.give,
    'Give',
    Icons.volunteer_activism_outlined,
    Icons.volunteer_activism,
    Feature.contributions,
  ),
  // In the middle, as on the web: private chats and requests are what members come back for.
  _Tab(
    Routes.connections,
    'Connections',
    Icons.chat_bubble_outline_rounded,
    Icons.chat_bubble_rounded,
    Feature.introductions,
  ),
  _Tab(Routes.events, 'Events', Icons.event_outlined, Icons.event_rounded, Feature.events),
  _Tab(Routes.more, 'More', Icons.menu_rounded, Icons.menu_rounded),
];

/// The signed-in frame: the tab bar, under every page a member can be on.
///
/// Pages opened from a tab (an event, Settings, the shop) sit above that tab's content but not
/// above this bar, so a member is never more than one tap from any tab. Tapping a tab goes to its
/// first page. On a page that belongs to no tab the bar highlights the tab the member came from.
class AppFrame extends ConsumerStatefulWidget {
  const AppFrame({required this.location, required this.child, super.key});

  /// The address showing now, to tell which tab is current.
  final String location;
  final Widget child;

  @override
  ConsumerState<AppFrame> createState() => _AppFrameState();
}

class _AppFrameState extends ConsumerState<AppFrame> {
  /// The last tab the member was on, kept for pages that belong to none.
  String _lastTab = Routes.home;

  @override
  Widget build(BuildContext context) {
    if (Routes.tabs.contains(widget.location)) _lastTab = widget.location;

    final settings = ref.watch(communitySettingsProvider).orDefault;
    final visible = [
      for (final t in _tabs)
        if (t.feature == null || settings.has(t.feature!)) t,
    ];
    final selected = visible.indexWhere((t) => t.path == _lastTab);
    final waiting = settings.has(Feature.introductions)
        ? ref.watch(introSummaryProvider).value?.waiting ?? 0
        : 0;

    // With the keyboard up the bar would only take room from what is being typed.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      body: BadgeWatcher(quiet: Routes.tabs.contains(widget.location), child: widget.child),
      bottomNavigationBar: typing
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ConnectionBanner(),
                AppTabBar(
                  selectedIndex: selected < 0 ? 0 : selected,
                  onSelected: (i) async {
                    final path = visible[i].path;
                    if (path == widget.location) return;
                    if (!await ref.read(unsavedWorkProvider).okToLeave(context)) return;
                    if (context.mounted) context.go(path);
                  },
                  items: [
                    for (final t in visible)
                      AppTabItem(
                        label: t.label,
                        icon: t.icon,
                        selectedIcon: t.selectedIcon,
                        badge: t.path == Routes.connections ? waiting : 0,
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}
