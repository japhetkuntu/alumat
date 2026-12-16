import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/lock/app_lock.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The phone's home screen widget. It draws natively from the last thing saved here, and never
/// talks to the server or sees the member's sign-in.
abstract interface class HomeScreenWidget {
  /// Null clears it, which is what a signed-out phone shows.
  Future<void> show(String? json);
}

class _NativeHomeScreenWidget implements HomeScreenWidget {
  const _NativeHomeScreenWidget();

  static const _channel = MethodChannel('com.alumunion.app/home_widget');

  @override
  Future<void> show(String? json) async {
    try {
      await _channel.invokeMethod<void>('show', json);
    } on Object catch (e) {
      debugPrint('Could not update the home screen widget: $e');
    }
  }
}

/// Null where there is no home screen widget, such as in tests on a computer.
final homeScreenWidgetProvider = Provider<HomeScreenWidget?>(
  (ref) => Platform.isIOS || Platform.isAndroid ? const _NativeHomeScreenWidget() : null,
);

/// What the widget should say. [profile] is ignored unless it is the signed-in member's own, so a
/// community switch never pairs one community's name with another's member.
String widgetContent({
  required Session session,
  required bool locked,
  MemberProfile? profile,
  bool? membershipActive,
  List<AlumniEvent> events = const [],
}) {
  final mine = profile != null && profile.id == session.member.id ? profile : null;
  final next = events.where((e) => !e.isPast).firstOrNull;
  String? present(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
  return jsonEncode({
    'community': session.institution.name,
    'color': ?session.institution.primaryColorHex,
    if (!locked) 'name': ?present(mine?.fullName),
    if (!locked) 'number': ?present(mine?.memberNumber),
    if (!locked && mine != null && membershipActive != null)
      'status': membershipActive ? 'Active member' : 'Dues unpaid',
    if (next != null) 'event': {'title': next.title, 'at': next.startDate.millisecondsSinceEpoch},
  });
}

/// Keeps the home screen widget in step with what the app knows.
class HomeWidgetGate extends ConsumerStatefulWidget {
  const HomeWidgetGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<HomeWidgetGate> createState() => _HomeWidgetGateState();
}

class _HomeWidgetGateState extends ConsumerState<HomeWidgetGate> {
  bool _sent = false;
  String? _last;

  void _show(String? json) {
    if (_sent && json == _last) return;
    _sent = true;
    _last = json;
    unawaited(ref.read(homeScreenWidgetProvider)!.show(json));
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(homeScreenWidgetProvider) == null) return widget.child;
    final sessions = ref.watch(sessionControllerProvider);
    if (!sessions.hasValue) return widget.child;
    final session = sessions.value?.current;
    if (session == null) {
      _show(null);
      return widget.child;
    }

    final settings = ref.watch(communitySettingsProvider);
    final profile = ref.watch(myProfileProvider);
    // Wait for the real answers, so opening the app doesn't blank a widget that was right.
    if (!settings.hasValue || !profile.hasValue || profile.isLoading) return widget.child;
    final features = settings.orDefault;

    bool? active;
    if (features.has(Feature.contributions)) {
      final status = ref.watch(membershipStatusProvider);
      if (status.isLoading) return widget.child;
      active = status.value?.isMembershipActive;
    }
    var events = const <AlumniEvent>[];
    if (features.has(Feature.events)) {
      final list = ref.watch(eventListProvider(EventListKind.upcoming));
      if (list.isLoading) return widget.child;
      events = list.value?.items ?? const [];
    }

    _show(
      widgetContent(
        session: session,
        // Until we know whether the app is locked, assume it is.
        locked: ref.watch(appLockEnabledProvider).value ?? true,
        profile: profile.value,
        membershipActive: active,
        events: events,
      ),
    );
    return widget.child;
  }
}
