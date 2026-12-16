import 'dart:async';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/viewer/open_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> signedIn(WidgetTester tester, {List<String> disabled = const []}) async {
    tester.view.physicalSize = const Size(1206, 2622); // iPhone 17 Pro at 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer(disabledFeatures: disabled);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          server.override,
          linkViewerProvider.overrideWithValue(
            (target) => Scaffold(body: Text('Viewing ${target.kind.name}: ${target.uri}')),
          ),
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    return server;
  }

  // Test images never load, so the gallery's spinner never stops: pump for a while instead of until still.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.dragUntilVisible(
        find.text(text),
        find.byType(Scrollable).last,
        const Offset(0, -200),
      );
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  Future<void> tapLabel(WidgetTester tester, String label) async {
    final target = find.bySemanticsLabel(label);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await settle(tester);
  }

  Future<void> swipeToNext(WidgetTester tester) async {
    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await settle(tester);
  }

  group('news and events', () {
    testWidgets('a post shows four of its six pictures, and every one swipes in the gallery', (
      tester,
    ) async {
      await signedIn(tester);
      await tapText(tester, 'New library wing opens');

      expect(find.text('+2'), findsOneWidget);
      await tapLabel(tester, 'Photo 4 of 6, and 2 more');

      expect(find.byType(GalleryScreen), findsOneWidget);
      expect(find.text('4 of 6'), findsOneWidget);
      await swipeToNext(tester);
      expect(find.text('5 of 6'), findsOneWidget);

      // A thumbnail jumps straight to its picture.
      await tester.tap(find.bySemanticsLabel('Show photo 1'));
      await settle(tester);
      expect(find.text('1 of 6'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      expect(find.byType(GalleryScreen), findsNothing);
      expect(find.text('+2'), findsOneWidget); // back on the post
    });

    testWidgets('a post plays each of its videos in the app', (tester) async {
      await signedIn(tester);
      await tapText(tester, 'New library wing opens');

      expect(find.text('Videos'), findsOneWidget);
      await tapLabel(tester, 'Play video 2 of 2');
      expect(find.text('Viewing video: https://vimeo.com/76979871'), findsOneWidget);
    });

    testWidgets('an event shows its banner once, its other pictures and its video', (tester) async {
      await signedIn(tester);
      await openTab(tester, 'Events');
      await tester.tap(find.text('Homecoming Picnic'));
      await settle(tester);

      // Banner plus two more, with the repeated banner left out.
      await tapLabel(tester, 'See all 3 photos');
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);

      // The Photos section opens the same gallery at the picture tapped. It is further down the page.
      await tester.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -240));
      await settle(tester);
      await tapLabel(tester, 'Photo 2 of 2');
      expect(find.text('3 of 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);

      await tapLabel(tester, 'Play video');
      expect(find.text('Viewing video: https://youtu.be/eIho2S0ZahI'), findsOneWidget);
    });
  });

  group('photo albums', () {
    Future<FakeMemberServer> openAlbums(WidgetTester tester) async {
      final server = await signedIn(tester);
      await openTab(tester, 'More');
      await tapText(tester, 'Photo albums');
      return server;
    }

    testWidgets('lists each album with how many photos it holds', (tester) async {
      await openAlbums(tester);

      expect(find.text('Homecoming 2026'), findsOneWidget);
      expect(find.text('45 photos'), findsOneWidget);
      expect(find.text('1 photo'), findsOneWidget);
      expect(find.text('No photos yet'), findsOneWidget);
    });

    testWidgets('search narrows the albums and says when nothing matches', (tester) async {
      await openAlbums(tester);

      await tester.enterText(find.byType(TextField), 'breakfast');
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(find.text('Women in Mining breakfast'), findsOneWidget);
      expect(find.text('Homecoming 2026'), findsNothing);

      await tester.enterText(find.byType(TextField), 'graduation');
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(find.text('No album matches "graduation"'), findsOneWidget);
      await tester.tap(find.text('Clear search'));
      await settle(tester);
      expect(find.text('Homecoming 2026'), findsOneWidget);
    });

    testWidgets('an album opens on its photos, and the gallery loads the rest as you swipe', (
      tester,
    ) async {
      final server = await openAlbums(tester);
      await tester.tap(find.text('Homecoming 2026'));
      await settle(tester);

      expect(find.textContaining('45 photos · Added'), findsOneWidget);
      expect(server.albumPhotoPages.first, 1);

      await tapLabel(tester, "Photo 3 of 45. The Vice-Chancellor's welcome");
      expect(find.text('3 of 45'), findsOneWidget);
      expect(find.text("The Vice-Chancellor's welcome"), findsOneWidget);

      // Jump near the end of the first 30 and the next page comes in by itself.
      tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(27);
      await settle(tester);
      expect(find.text('28 of 45'), findsOneWidget);
      expect(server.albumPhotoPages, contains(2));

      for (var i = 0; i < 3; i++) {
        await swipeToNext(tester);
      }
      expect(find.text('31 of 45'), findsOneWidget);
    });

    testWidgets('an empty album says so, and a group album says who it is for', (tester) async {
      await openAlbums(tester);
      await tester.tap(find.text('Site visit: Tarkwa mine'));
      await settle(tester);
      expect(find.text('No photos in this album yet'), findsOneWidget);

      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.text('Women in Mining breakfast'));
      await settle(tester);
      expect(find.text('Group members only'), findsOneWidget);
    });

    testWidgets('an album you cannot see reads as gone', (tester) async {
      await signedIn(tester);
      final context = tester.element(find.byType(AppTabBar));
      unawaited(GoRouterHelper(context).push('/albums/a-hidden'));
      await settle(tester);
      expect(find.text('This album is no longer here'), findsOneWidget);
    });

    testWidgets('a community without albums has no row for them', (tester) async {
      await signedIn(tester, disabled: ['PhotoAlbums']);
      await openTab(tester, 'More');
      expect(find.text('Photo albums'), findsNothing);
    });
  });

  test('video stills come from YouTube; Vimeo has none', () {
    expect(
      videoThumbnailFor(Uri.parse('https://youtu.be/eIho2S0ZahI')).toString(),
      'https://i.ytimg.com/vi/eIho2S0ZahI/hqdefault.jpg',
    );
    expect(videoThumbnailFor(Uri.parse('https://vimeo.com/76979871')), isNull);
  });
}
