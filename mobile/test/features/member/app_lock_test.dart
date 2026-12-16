import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/lock/app_lock.dart';
import 'package:alumunion_app/core/lock/app_lock_gate.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

class FakeLock implements AppLockDevice {
  FakeLock({this.enabled = false, this.answer = true, this.name = 'Face ID'});

  bool enabled;
  bool answer;
  String? name;
  int asked = 0;

  @override
  Future<String?> method() async => name;

  @override
  Future<bool> authenticate(String reason) async {
    asked++;
    return answer;
  }

  @override
  Future<bool> readEnabled() async => enabled;

  @override
  Future<void> writeEnabled({required bool enabled}) async => this.enabled = enabled;
}

void main() {
  var now = DateTime(2026, 12, 16, 9);

  Future<void> open(WidgetTester tester, FakeLock lock, {bool signedIn = true}) async {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(
              signedIn
                  ? SessionState(sessions: [session('a')], currentInstitutionId: 'a')
                  : const SessionState(),
            ),
          ),
          appLockDeviceProvider.overrideWithValue(lock),
          appLockClockProvider.overrideWithValue(() => now),
          FakeMemberServer().override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> awayFor(WidgetTester tester, Duration time) async {
    final binding = tester.binding;
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(binding.handleAppLifecycleStateChanged);
    now = now.add(time);
    [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);
    await tester.pumpAndSettle();
  }

  final locked = find.text('AlumUnion is locked');

  testWidgets('with the lock off the app opens as usual', (tester) async {
    final lock = FakeLock();
    await open(tester, lock);
    expect(locked, findsNothing);
    expect(find.byType(AppTabBar), findsOneWidget);
    expect(lock.asked, 0);
  });

  testWidgets('with the lock on it asks at once, and stays shut until the answer is yes', (
    tester,
  ) async {
    final lock = FakeLock(enabled: true, answer: false);
    await open(tester, lock);
    expect(lock.asked, 1);
    expect(locked, findsOneWidget);
    expect(find.byType(AppTabBar), findsNothing);

    lock.answer = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(locked, findsNothing);
    expect(find.byType(AppTabBar), findsOneWidget);
  });

  testWidgets('a short trip away does not lock it; a longer one does', (tester) async {
    final lock = FakeLock(enabled: true);
    await open(tester, lock);
    expect(locked, findsNothing);

    lock.answer = false;
    await awayFor(tester, const Duration(seconds: 10));
    expect(locked, findsNothing);

    await awayFor(tester, const Duration(minutes: 2));
    expect(locked, findsOneWidget);
  });

  testWidgets('nobody signed in means nothing to lock', (tester) async {
    final lock = FakeLock(enabled: true, answer: false);
    await open(tester, lock, signedIn: false);
    expect(locked, findsNothing);
    expect(lock.asked, 0);
  });

  testWidgets('someone who cannot unlock can sign out', (tester) async {
    final lock = FakeLock(enabled: true, answer: false);
    await open(tester, lock);
    await tester.tap(find.text('Sign out instead'));
    await tester.pumpAndSettle();
    expect(locked, findsNothing);
    expect(find.byType(AppTabBar), findsNothing);
  });

  testWidgets('a phone whose lock was removed is not shut out', (tester) async {
    await open(tester, FakeLock(enabled: true, answer: false, name: null));
    expect(locked, findsNothing);
    expect(find.byType(AppTabBar), findsOneWidget);
  });

  testWidgets('turning it on in Settings needs a yes, and does not lock at once', (tester) async {
    final lock = FakeLock(answer: false);
    await open(tester, lock);
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Settings'), 200);
    await tester.ensureVisible(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('App lock'));
    await tester.pumpAndSettle();
    expect(lock.enabled, isFalse);

    lock.answer = true;
    await tester.tap(find.text('App lock'));
    await tester.pumpAndSettle();
    expect(lock.enabled, isTrue);
    expect(locked, findsNothing);
  });
}
