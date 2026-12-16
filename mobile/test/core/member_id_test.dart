import 'package:alumunion_app/core/widgets/member_id.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> show(WidgetTester tester, String value) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 240,
            child: MemberIdText(value, style: const TextStyle(fontSize: 18)),
          ),
        ),
      ),
    ),
  );

  double sizeOf(WidgetTester tester, String value) =>
      tester.widget<Text>(find.text(value)).style!.fontSize!;

  testWidgets('a short number shows at full size', (tester) async {
    await show(tester, 'M-42');
    expect(sizeOf(tester, 'M-42'), 18);
  });

  testWidgets('a very long one stops shrinking and wraps without overflowing', (tester) async {
    final long = 'UMAT/ALUMNI/MINING/${'2020-' * 12}00042';
    await show(tester, long);
    expect(sizeOf(tester, long), 13);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping it copies the whole number', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    await show(tester, 'UMAT/2020/0042');
    await tester.tap(find.text('UMAT/2020/0042'));
    await tester.pumpAndSettle();
    expect(copied, 'UMAT/2020/0042');
    expect(find.text('Member number copied'), findsOneWidget);
  });
}
