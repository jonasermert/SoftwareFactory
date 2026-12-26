import 'package:factory_device_cards/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('starts with synthetic data and keeps a saved card', (
    tester,
  ) async {
    const language = String.fromEnvironment('EXPECTED_LANGUAGE');
    if (language != '')
      expect(tester.platformDispatcher.locale.languageCode, language);
    await app.main();
    await tester.pumpAndSettle();
    for (final card in app.syntheticCards) expect(find.text(card), findsOne);
    await tester.enterText(find.byType(TextField), 'Testkarte');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Testkarte'), findsOne);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    // Read the platform store again instead of the cached instance.
    final store = await SharedPreferences.getInstance();
    await store.reload();
    expect(store.getStringList('cards'), [...app.syntheticCards, 'Testkarte']);
  });
}
