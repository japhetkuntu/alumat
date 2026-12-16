import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final chosen = <int>[];

  Future<void> show(WidgetTester tester) async {
    chosen.clear();
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            bottomNavigationBar: AppTabBar(
              selectedIndex: selected,
              onSelected: (i) {
                chosen.add(i);
                setState(() => selected = i);
              },
              items: [
                for (final label in ['Home', 'Give', 'Connections', 'Events', 'More'])
                  AppTabItem(label: label, icon: Icons.circle_outlined, selectedIcon: Icons.circle),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('a tap chooses a tab', (tester) async {
    await show(tester);
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(chosen, [3]);
  });

  testWidgets('sliding along the bar chooses the tab the thumb lets go on, and only that one', (
    tester,
  ) async {
    await show(tester);
    final from = tester.getCenter(find.text('Home'));
    final to = tester.getCenter(find.text('Events'));
    final thumb = await tester.startGesture(from);
    for (var i = 1; i <= 12; i++) {
      await thumb.moveTo(Offset.lerp(from, to, i / 12)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(chosen, isEmpty);
    await thumb.up();
    await tester.pumpAndSettle();
    expect(chosen, [3]);
  });

  testWidgets('sliding away and back again chooses nothing', (tester) async {
    await show(tester);
    final home = tester.getCenter(find.text('Home'));
    final thumb = await tester.startGesture(home);
    await thumb.moveBy(const Offset(60, 0));
    await tester.pump();
    await thumb.moveBy(const Offset(140, 0));
    await tester.pump();
    await thumb.moveTo(home);
    await tester.pump();
    await thumb.up();
    await tester.pumpAndSettle();
    expect(chosen, isEmpty);
  });
}
