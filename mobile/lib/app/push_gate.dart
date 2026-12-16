import 'dart:async';
import 'dart:io';

import 'package:alumunion_app/app/open_route.dart';
import 'package:alumunion_app/app/router.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/core/push/push_messaging.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Connects push notifications to the app: registers this phone for the member's communities, opens
/// the right screen when a notification is tapped, and refreshes the bell when one arrives.
class PushGate extends ConsumerStatefulWidget {
  const PushGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PushGate> createState() => _PushGateState();
}

class _PushGateState extends ConsumerState<PushGate> {
  final _subscriptions = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    final messaging = ref.read(pushMessagingProvider);
    if (messaging is NoPushMessaging) return;
    _subscriptions.addAll([
      messaging.taps.listen(_opened, onError: (Object _) {}),
      messaging.arrivals.listen((_) => _refresh(), onError: (Object _) {}),
      messaging.tokenChanges.listen((_) => _register(), onError: (Object _) {}),
    ]);
    // Again whenever someone signs in or out of a community, or switches between them.
    ref.listenManual(
      sessionControllerProvider.select((s) {
        final state = s.value;
        if (state == null || !state.isSignedIn) return null;
        final accounts = state.sessions.map((a) => a.institution.id).toList()..sort();
        return '${state.currentInstitutionId}|${accounts.join(',')}';
      }),
      (_, accounts) {
        if (accounts != null) _register();
      },
      fireImmediately: true,
    );
  }

  Future<void> _registering = Future.value();

  /// One run at a time, so the account being shown is always the last to register.
  void _register() => _registering = _registering.then((_) => _registerAccounts());

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel().ignore();
    }
    super.dispose();
  }

  /// Registers this phone for every community signed in with the same email as the one being
  /// shown. The server keeps a phone for one person, so the one being shown goes last and wins if
  /// an older account here belongs to someone else.
  Future<void> _registerAccounts() async {
    if (!mounted) return;
    final token = await ref.read(pushMessagingProvider).token();
    if (token == null || !mounted) return;
    final state = ref.read(sessionControllerProvider).value;
    final current = state?.current;
    if (state == null || current == null) return;

    final email = current.member.email.toLowerCase();
    final accounts = [...state.others.where((s) => s.member.email.toLowerCase() == email), current];
    for (final account in accounts) {
      if (!mounted) return;
      try {
        await ref
            .read(accountApiProvider(account.institution))
            .post<void>(
              'devicetokens',
              (_) {},
              body: {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'},
            );
      } on Object catch (e) {
        // Tried again the next time the app opens.
        debugPrint('Could not register this phone for push: $e');
      }
    }
  }

  void _refresh() {
    if (!mounted || !(ref.read(sessionControllerProvider).value?.isSignedIn ?? false)) return;
    ref
      ..invalidate(notificationListProvider)
      ..invalidate(unreadNotificationsProvider);
  }

  Future<void> _opened(Map<String, Object?> data) async {
    final state = await ref.read(sessionControllerProvider.future);
    if (!mounted) return;
    // Only for an account still signed in on this phone.
    final target = state.sessions
        .where((s) => s.institution.id == data['institutionId'] && s.member.id == data['memberId'])
        .firstOrNull;
    if (target == null) return;
    if (state.currentInstitutionId != target.institution.id) {
      await ref.read(sessionControllerProvider.notifier).switchTo(target.institution.id);
    }
    // After the frame: the app may have only just started, or just changed community.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh();
      final context = ref.read(routerProvider).routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      final url = data['actionUrl'];
      openRoute(context, appRouteFor(url is String ? url : null) ?? Routes.notifications);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
