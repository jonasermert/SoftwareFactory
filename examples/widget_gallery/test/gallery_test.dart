import 'package:factory_widget_gallery/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('package and name identify each example', () {
    expect(entries.map((e) => e.id).toSet().length, entries.length);
    expect(entries.last.builders.containsKey(Sample.error), isFalse);
  });

  testWidgets('breakpoint, text scaling and direction', (tester) async {
    for (final width in [320.0, 479.0, 480.0, 768.0]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: SizedBox(width: width, child: Builder(builder: demo)),
            ),
          ),
        ),
      ));
      expect(find.text(width < 480 ? 'Compact' : 'Two-column'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('archive and search keep separate state coverage',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: Gallery(entries: entries)));
    await tester.tap(find.text('error'));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be opened'), findsWidgets);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('search/Folder').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Missing conditions · error'), findsOneWidget);
    expect(find.text('No example'), findsWidgets);
    await tester.tap(find.text('empty'));
    await tester.pumpAndSettle();
    expect(find.text('No entries'), findsWidgets);
    await tester.tap(find.text('loading'));
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsWidgets);
  });

  testWidgets('guidelines reject a small target on both platforms',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: Semantics(
                    button: true,
                    label: 'Open folder',
                    child: GestureDetector(
                        onTap: () {},
                        child: const SizedBox.square(
                            dimension: 16,
                            child: Icon(Icons.folder, size: 16))))))));
    for (final guideline in [
      androidTapTargetGuideline,
      iOSTapTargetGuideline
    ]) {
      final result = await guideline.evaluate(tester);
      expect(result.passed, isFalse);
    }
  });

  testWidgets('touch area exceeds the icon size', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: demo)),
    ));
    expect(tester.getSize(find.byType(IconButton)).shortestSide,
        greaterThanOrEqualTo(48));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  });
}
