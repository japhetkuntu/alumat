import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_bell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// One tab of the shell, by the index of its branch in the router.
class _Tab {
  const _Tab(this.branch, this.label, this.icon, this.selectedIcon, [this.feature]);

  final int branch;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// The feature the community must have switched on for this tab to show.
  final Feature? feature;
}

const _tabs = [
  _Tab(0, 'Home', Icons.home_outlined, Icons.home),
  _Tab(
    1,
    'Give',
    Icons.volunteer_activism_outlined,
    Icons.volunteer_activism,
    Feature.contributions,
  ),
  // In the middle, as on the web: private chats and requests are what members come back for.
  _Tab(2, 'Connections', Icons.chat_bubble_outline, Icons.chat_bubble, Feature.introductions),
  _Tab(3, 'Events', Icons.event_outlined, Icons.event, Feature.events),
  _Tab(4, 'More', Icons.menu, Icons.menu),
];

/// The signed-in frame, with the member portal's mobile tabs.
class AppShell extends ConsumerWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final visible = [
      for (final t in _tabs)
        if (t.feature == null || settings.has(t.feature!)) t,
    ];
    final selected = visible.indexWhere((t) => t.branch == shell.currentIndex);
    final waiting = settings.has(Feature.introductions)
        ? ref.watch(introSummaryProvider).value?.waiting ?? 0
        : 0;
    Widget icon(_Tab t, IconData data) => t.branch == 2 && waiting > 0
        ? Semantics(
            label: '$waiting waiting',
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(data),
                Positioned(top: -4, right: -10, child: UnreadCount(waiting)),
              ],
            ),
          )
        : Icon(data);

    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        // A hidden tab can still be open (a link led there): then no tab is highlighted.
        selectedIndex: selected < 0 ? 0 : selected,
        indicatorColor: selected < 0 ? Colors.transparent : null,
        onDestinationSelected: (i) {
          final branch = visible[i].branch;
          shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
        },
        destinations: [
          for (final t in visible)
            NavigationDestination(
              icon: icon(t, t.icon),
              selectedIcon: icon(t, t.selectedIcon),
              label: t.label,
            ),
        ],
      ),
    );
  }
}
