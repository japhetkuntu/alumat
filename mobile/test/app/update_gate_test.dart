import 'package:alumunion_app/app/update_gate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('isOlderVersion', () {
    for (final (installed, minimum, older) in [
      ('1.0.0', '1.0.1', true),
      ('1.9.0', '1.10.0', true),
      ('1.2', '1.2.0', false),
      ('1.2.0', '1.2.0', false),
      ('2.0.0', '1.9.9', false),
      ('1.0.0+7', '1.0.0', false),
      ('1.0.0', 'soon', false),
      ('1.0.0', '', false),
    ]) {
      test('$installed against $minimum', () => expect(isOlderVersion(installed, minimum), older));
    }
  });

  Future<void> open(WidgetTester tester, RequiredUpdate? answer) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [updateCheckProvider.overrideWithValue(() async => answer)],
        child: const MaterialApp(home: UpdateGate(child: Text('the app'))),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a current version gets the app', (tester) async {
    await open(tester, null);
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('an old version gets the update screen instead', (tester) async {
    await open(tester, RequiredUpdate(storeUrl: Uri.parse('https://example.test/app')));
    expect(find.text('the app'), findsNothing);
    expect(find.text('Update'), findsOneWidget);
  });

  testWidgets('without a store link it says where to go, with no dead button', (tester) async {
    await open(tester, const RequiredUpdate());
    expect(find.textContaining('from your app store'), findsOneWidget);
    expect(find.text('Update'), findsNothing);
  });
}
