// Every screen, on a small phone and with large text, with amounts in the tens of millions and
// long names. Fails on a layout overflow, and on an amount of money that is cut off or split
// over two lines, which Flutter does not report by itself.
import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/widgets/tile_map.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

const _money = 87654321.5;

final _amountKey = RegExp(
  '(amount|price|collected|target|totalPaid|totalGiven|raised|outstanding|fee)',
  caseSensitive: false,
);

Object? _stretch(Object? value, [String key = '']) => switch (value) {
  final Map<dynamic, dynamic> m => {
    for (final e in m.entries) e.key as String: _stretch(e.value, e.key as String),
  },
  final List<dynamic> l => [for (final v in l) _stretch(v, key)],
  final num n when n > 0 && _amountKey.hasMatch(key) && !key.contains('ercent') => _money,
  final String s when key == 'title' => '$s for the Old Students of the Western Region',
  String() when key == 'firstName' => 'Nana Akosua Serwaa',
  String() when key == 'lastName' => 'Owusu-Ansah Acheampong',
  final String s when key.endsWith('Name') && key != 'categoryName' => '$s Owusu-Ansah Acheampong',
  _ => value,
};

Future<void> _loadFonts() async {
  final loader = FontLoader('IBMPlexSans');
  for (final w in [400, 500, 600, 700]) {
    loader.addFont(rootBundle.load('assets/fonts/IBMPlexSans-$w.ttf'));
  }
  await loader.load();
}

final RegExp _wholeAmount = RegExp(r'^GH₵[\d,]+(\.\d+)?[KMB]?$');

/// Amounts on screen that a reader would see cut off or broken across lines.
List<String> _brokenAmounts(WidgetTester tester) {
  final found = <String>[];
  for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
    final text = p.text.toPlainText();
    if (!p.attached || !p.hasSize || !_wholeAmount.hasMatch(text)) continue;
    final boxes = p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length));
    final lines = {for (final b in boxes) b.top.round()}.length;
    if (p.didExceedMaxLines || lines > 1) {
      found.add('$text is ${p.didExceedMaxLines ? 'cut off' : 'split over $lines lines'}');
    } else if (p.getMaxIntrinsicWidth(double.infinity) > p.size.width + 1) {
      found.add('$text is clipped (${p.size.width.round()}px)');
    }
  }
  return found;
}

const List<String> _screens = [
  Routes.home,
  Routes.give,
  Routes.connections,
  Routes.events,
  Routes.more,
  Routes.directory,
  '/event/ev1',
  '/campaign/c1',
  '/campaign/c2',
  Routes.news,
  '/news/n1',
  Routes.notifications,
  Routes.profile,
  Routes.editProfile,
  Routes.settings,
  Routes.notificationSettings,
  Routes.changePassword,
  Routes.deleteAccount,
  Routes.blockedMembers,
  Routes.certificate,
  Routes.forum,
  '/forum/thread/t1',
  Routes.communities,
  '/groups/g1',
  Routes.jobs,
  Routes.jobsSuggest,
  Routes.mentorship,
  Routes.mentorApply,
  Routes.polls,
  Routes.resources,
  Routes.albums,
  Routes.spotlights,
  Routes.spotlightShare,
  Routes.leaderboard,
  Routes.referrals,
  Routes.alumniMap,
  Routes.alumniMapJoin,
  Routes.calendar,
  Routes.store,
  Routes.storeCart,
  Routes.storeOrders,
  Routes.services,
  Routes.serviceRequests,
  Routes.businesses,
  Routes.myBusiness,
  Routes.businessForm,
];

void main() {
  setUpAll(_loadFonts);

  for (final (name, size, textScale) in [
    ('a small phone', const Size(320, 640), 1.0),
    ('large text', const Size(375, 812), 1.35),
  ]) {
    testWidgets('everything fits on $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final problems = <String>{};
      var where = 'start';
      final report = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = details.toString();
        if (!text.contains('overflowed')) return report?.call(details);
        final at = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(text)?.group(0) ?? '?';
        problems.add('$where  ${details.exceptionAsString().split('\n').first}  ($at)');
      };

      try {
        final server = FakeMemberServer(rewrite: _stretch);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionStoreProvider.overrideWithValue(
                InMemorySessionStore(
                  SessionState(sessions: [session('a')], currentInstitutionId: 'a'),
                ),
              ),
              mapTilesEnabledProvider.overrideWithValue(false),
              server.override,
            ],
            child: const AlumUnionApp(),
          ),
        );
        Future<void> settle() async {
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 250));
          }
        }

        await settle();
        final router = GoRouter.of(tester.element(find.byType(AppTabBar)));
        for (final path in _screens) {
          where = path;
          router.go(path);
          await settle();
          for (var page = 0; page < 5; page++) {
            problems.addAll(_brokenAmounts(tester).map((p) => '$where  $p'));
            final list = find
                .byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)
                .hitTestable();
            if (list.evaluate().isEmpty) break;
            final position = tester.state<ScrollableState>(list.first).position;
            if (position.pixels >= position.maxScrollExtent) break;
            position.jumpTo(
              (position.pixels + size.height * 0.6).clamp(0, position.maxScrollExtent),
            );
            await settle();
          }
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      } finally {
        FlutterError.onError = report;
      }

      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
