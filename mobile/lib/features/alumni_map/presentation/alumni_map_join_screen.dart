import 'dart:async';

import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/tile_map.dart';
import 'package:alumunion_app/features/alumni_map/data/alumni_map_repository.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Placing, moving or removing the member's own pin. They point at their town on the map, so the
/// app never asks the phone where they are.
class AlumniMapJoinScreen extends ConsumerStatefulWidget {
  const AlumniMapJoinScreen({super.key});

  @override
  ConsumerState<AlumniMapJoinScreen> createState() => _AlumniMapJoinScreenState();
}

class _AlumniMapJoinScreenState extends ConsumerState<AlumniMapJoinScreen> {
  late final TileMapController _map;
  late final TextEditingController _place;
  MapMember? _mine;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(myProfileProvider).value;
    final me = ref.read(sessionControllerProvider).value?.current?.member.id;
    final members = ref.read(mapMembersProvider).value ?? const <MapMember>[];
    _mine = members.where((m) => m.id == me).firstOrNull;
    // Ghana to start with, where most members are.
    _map = TileMapController(
      center: _mine?.point ?? const GeoPoint(7.5, -1.2),
      zoom: _mine == null ? 6 : 9,
    );
    _place = TextEditingController(text: _mine?.location ?? profile?.location ?? '');
  }

  @override
  void dispose() {
    _map.dispose();
    _place.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(AlumniMapRepository) action, String done) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action(ref.read(alumniMapRepositoryProvider));
      ref
        ..invalidate(mapMembersProvider)
        ..invalidate(myProfileProvider);
      unawaited(HapticFeedback.mediumImpact());
      if (!mounted) return;
      context.pop();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final place = _place.text.trim();
    if (place.isEmpty) return setState(() => _error = 'Enter your town or city.');
    if (_mine == null && _map.zoom < 5) {
      return setState(() => _error = 'Zoom in until the pin is on your town.');
    }
    unawaited(
      _run(
        (r) => r.join(_map.center, location: place),
        _mine == null ? "You're on the map" : 'Pin moved',
      ),
    );
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Take yourself off the map?'),
        content: const Text('Your pin is deleted. You can add it again any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Take me off'),
          ),
        ],
      ),
    );
    if (ok ?? false) await _run((r) => r.leave(), "You're off the map");
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      appBar: AppBar(title: Text(_mine == null ? 'Add yourself' : 'Your pin')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(child: TileMap(controller: _map)),
                // The point of the pin, not its middle, marks the spot.
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 50),
                    child: Icon(
                      Icons.location_on,
                      size: 56,
                      color: theme.colorScheme.primary,
                      shadows: const [Shadow(color: Color(0x40000000), blurRadius: 8)],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!keyboard) ...[
                    Text(
                      'Move the map until the pin is on your town',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: Gap.xs),
                    Text(
                      'Members see your name, photo and town. The pin is rounded to about 10 km.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: Gap.md),
                  ],
                  TextField(
                    controller: _place,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Town or city',
                      hintText: 'Kumasi, Ghana',
                    ),
                  ),
                  if (_error != null) ...[const SizedBox(height: Gap.md), FormError(_error)],
                  const SizedBox(height: Gap.md),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: Text(_mine == null ? 'Put me on the map' : 'Save my pin'),
                  ),
                  if (_mine != null && !keyboard)
                    TextButton(
                      onPressed: _busy ? null : _remove,
                      style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
                      child: const Text('Take me off the map'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
