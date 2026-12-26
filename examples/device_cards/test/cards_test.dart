import 'dart:io';

import 'package:factory_device_cards/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<SharedPreferences> store([Map<String, Object> extra = const {}]) {
    SharedPreferences.setMockInitialValues({'cards': syntheticCards, ...extra});
    return SharedPreferences.getInstance();
  }

  testWidgets('a draft survives restoration and becomes a card once', (
    tester,
  ) async {
    final data = await store();
    await tester.pumpWidget(CardsApp(store: data));
    await tester.enterText(find.byType(TextField), 'Entwurf Ä');
    await tester.pump();
    await tester.restartAndRestore();
    expect(find.text('Entwurf Ä'), findsOne);
    expect(data.getStringList('cards'), syntheticCards);
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(data.getStringList('cards'), [...syntheticCards, 'Entwurf Ä']);
  });

  testWidgets('cancelling the dialog keeps the previous folder', (
    tester,
  ) async {
    final data = await store({'folder': '/missing/factory'});
    await tester.runAsync(() async {
      await tester.pumpWidget(
        CardsApp(store: data, pickFolder: () async => null),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    const problem = 'Der Ordner wurde nicht gefunden. Wähle ihn erneut aus.';
    expect(find.text(problem), findsOne);
    await tester.tap(find.text('Ordner öffnen'));
    await tester.pumpAndSettle();
    expect(find.text(problem), findsOne);
    expect(data.getString('folder'), '/missing/factory');
  });

  test('reads names in order and explains a denied folder', () async {
    final root = Directory.systemTemp.createTempSync('cards-');
    addTearDown(() => root.deleteSync(recursive: true));
    for (final name in ['b.txt', 'ä.txt', 'a.txt'])
      File('${root.path}/$name').createSync();
    expect((await readFolder(root.path)).$1, ['a.txt', 'b.txt', 'ä.txt']);
    if (Platform.isWindows) return;
    Process.runSync('chmod', ['000', root.path]);
    addTearDown(() => Process.runSync('chmod', ['700', root.path]));
    final (names, problem) = await readFolder(root.path);
    expect(names, isEmpty);
    expect(problem, startsWith('Kein Zugriff auf diesen Ordner.'));
  });
}
