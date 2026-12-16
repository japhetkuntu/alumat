import 'dart:async';
import 'dart:math' as math;

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tile_map.dart';
import 'package:alumunion_app/features/alumni_map/data/alumni_map_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Where the community lives: the members who chose to appear, on a map and as a list of places.
class AlumniMapScreen extends ConsumerStatefulWidget {
  const AlumniMapScreen({super.key});

  @override
  ConsumerState<AlumniMapScreen> createState() => _AlumniMapScreenState();
}

class _AlumniMapScreenState extends ConsumerState<AlumniMapScreen> {
  final _map = TileMapController(center: const GeoPoint(18, 0), zoom: 1.6);
  final _search = TextEditingController();

  @override
  void dispose() {
    _map.dispose();
    _search.dispose();
    super.dispose();
  }

  List<MapMember> _matching(List<MapMember> all) {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return all;
    return [
      for (final m in all)
        if (m.name.toLowerCase().contains(q) || (m.location ?? '').toLowerCase().contains(q)) m,
    ];
  }

  void _show(List<MapMember> people) {
    unawaited(HapticFeedback.selectionClick());
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _PeopleSheet(people: people),
    ).ignore();
  }

  /// Members close enough on screen to overlap become one marker with a count.
  List<List<MapMember>> _clusters(List<MapMember> members) {
    final world = 256 * math.pow(2, _map.zoom);
    final clusters = <(Offset, List<MapMember>)>[];
    for (final m in members) {
      final at = Mercator.project(m.point) * world.toDouble();
      final near = clusters.where((c) => (c.$1 - at).distance < 96).firstOrNull;
      if (near == null) {
        clusters.add((at, [m]));
      } else {
        near.$2.add(m);
      }
    }
    return [for (final c in clusters) c.$2];
  }

  MapMarker _marker(List<MapMember> people) {
    final first = people.first;
    final spread = people.any((m) => m.point != first.point);
    final one = people.length == 1;
    return MapMarker(
      point: first.point,
      size: 152,
      // The marker is centred on its place, so the pin fills the top half and its tip is the middle.
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: 76,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Semantics(
              button: true,
              label: one ? first.name : '${people.length} members',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () {
                  if (spread && _map.zoom < 9) {
                    unawaited(HapticFeedback.selectionClick());
                    _map.flyTo(first.point, _map.zoom + 2.5);
                  } else {
                    _show(people);
                  }
                },
                child: _FacePin(people: people),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(mapMembersProvider);
    final all = async.value;
    final me = ref.watch(sessionControllerProvider).value?.current?.member.id;
    final joined = all?.any((m) => m.id == me) ?? false;
    final shown = _matching(all ?? const []);

    final places = <String, List<MapMember>>{};
    for (final m in shown) {
      final place = (m.location ?? '').trim();
      (places[place.isEmpty ? 'Somewhere unnamed' : place] ??= []).add(m);
    }
    final ranked = places.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    return Scaffold(
      appBar: AppBar(title: const Text('Alumni map')),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ListenableBuilder(
                    listenable: _map,
                    builder: (context, _) => TileMap(
                      controller: _map,
                      markers: [for (final c in _clusters(shown)) _marker(c)],
                    ),
                  ),
                ),
                Positioned(
                  right: Gap.md,
                  bottom: Gap.md,
                  child: IconButton.filled(
                    tooltip: 'Show the whole world',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.foreground,
                    ),
                    icon: const Icon(Icons.public_rounded),
                    onPressed: () => _map.flyTo(const GeoPoint(18, 0), 1.6),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: switch (async) {
              AsyncValue(value: != null) => ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  Gap.page,
                  Gap.lg,
                  Gap.page,
                  Gap.xl + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  if (all!.isNotEmpty) ...[
                    TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search a name or place',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                    const SizedBox(height: Gap.lg),
                  ],
                  if (!joined) ...[
                    Panel(
                      onTap: () => context.push(Routes.alumniMapJoin),
                      child: const _Row(
                        icon: Icons.add_location_alt_rounded,
                        title: 'Add yourself to the map',
                        detail:
                            'Let classmates nearby find you. Only your town, never your address.',
                      ),
                    ),
                    const SizedBox(height: Gap.lg),
                  ],
                  if (ranked.isNotEmpty) ...[
                    SectionHeader(
                      '${shown.length} ${shown.length == 1 ? 'member' : 'members'} in '
                      '${ranked.length} ${ranked.length == 1 ? 'place' : 'places'}',
                    ),
                    PanelList(
                      children: [
                        for (final place in ranked)
                          ListTile(
                            leading: const Icon(Icons.place_outlined),
                            title: Text(place.key),
                            trailing: Text('${place.value.length}'),
                            onTap: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              _map.flyTo(place.value.first.point, 9);
                              _show(place.value);
                            },
                          ),
                      ],
                    ),
                  ] else if (all.isNotEmpty)
                    const EmptyState(
                      scene: Scene.search,
                      title: 'Nobody on the map matches that',
                      message: 'Try another name, or a town or country.',
                    )
                  else
                    const EmptyState(
                      scene: Scene.map,
                      title: "Nobody is on the map yet. You'd be the first.",
                      message:
                          'As classmates add their town, you will see who lives near you, '
                          'and who to look up when you travel.',
                    ),
                  if (joined) ...[
                    const SizedBox(height: Gap.lg),
                    Panel(
                      onTap: () => context.push(Routes.alumniMapJoin),
                      child: const _Row(
                        icon: Icons.where_to_vote_rounded,
                        title: "You're on the map",
                        detail: 'Move your pin or take yourself off.',
                      ),
                    ),
                  ],
                ],
              ),
              AsyncError(:final error) => SingleChildScrollView(
                child: ErrorState(
                  error: error,
                  title: "The map couldn't load",
                  onRetry: () => ref.invalidate(mapMembersProvider),
                ),
              ),
              _ => ListView(
                padding: const EdgeInsets.all(Gap.page),
                children: const [LoadingState(Loading.map, count: 3)],
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// Classmates at a place: their faces in a pin, and how many there are when it is more than one.
class _FacePin extends StatelessWidget {
  const _FacePin({required this.people});

  final List<MapMember> people;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final one = people.length == 1;
    final face = one ? 46.0 : 34.0;
    // Photos first: a face says more than initials.
    final faces = [
      ...people.where((m) => (m.photoUrl ?? '').isNotEmpty),
      ...people.where((m) => (m.photoUrl ?? '').isEmpty),
    ].take(3).toList();
    const step = 22.0;
    const shadow = [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 3))];
    final color = one ? Colors.white : scheme.primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(32),
            boxShadow: shadow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: face + step * (faces.length - 1),
                  height: face,
                  child: Stack(
                    children: [
                      for (final (i, m) in faces.indexed.toList().reversed)
                        Positioned(
                          left: i * step,
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: one ? null : Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: PersonAvatar(name: m.name, photoUrl: m.photoUrl, size: face),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!one)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, right: 8),
                    child: Text(
                      '${people.length}',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        CustomPaint(size: const Size(16, 9), painter: _PinTail(color)),
      ],
    );
  }
}

class _PinTail extends CustomPainter {
  const _PinTail(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close(),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_PinTail old) => old.color != color;
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.detail});

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: theme.colorScheme.primary, size: 28),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(detail, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const Icon(Icons.chevron_right, size: 20),
      ],
    );
  }
}

class _PeopleSheet extends ConsumerWidget {
  const _PeopleSheet({required this.people});

  final List<MapMember> people;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final directory = settings.has(Feature.directory);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.only(bottom: Gap.lg + MediaQuery.paddingOf(context).bottom),
        children: [
          for (final m in people)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 2),
              leading: PersonAvatar(name: m.name, photoUrl: m.photoUrl, size: 44),
              title: Text(m.name),
              subtitle: Text(
                [
                  if ((m.location ?? '').trim().isNotEmpty) m.location!.trim(),
                  if (settings.hasGraduationYears && m.graduationYear > 0)
                    settings.yearLabel(m.graduationYear),
                ].join(' · '),
              ),
              trailing: directory ? const Icon(Icons.chevron_right, size: 20) : null,
              onTap: directory
                  ? () {
                      final router = GoRouter.of(context);
                      Navigator.pop(context);
                      unawaited(router.push(Routes.directorySearch(m.name)));
                    }
                  : null,
            ),
        ],
      ),
    );
  }
}
