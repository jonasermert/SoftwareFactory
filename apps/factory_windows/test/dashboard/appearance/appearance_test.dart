import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_dashboard/appearance/german.dart';
import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/analytics_fixture.dart';
import '../quality/preview_test.dart' show fixture;

Future<void> switchTo(WidgetTester tester, String code) async {
  final finder = find.byKey(ValueKey('language-$code'));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in ['Geist', 'GeistMono', 'MaterialIcons']) {
      final path = family == 'MaterialIcons'
          ? 'fonts/MaterialIcons-Regular.otf'
          : 'assets/fonts/$family.ttf';
      final loader = FontLoader(family)..addFont(rootBundle.load(path));
      await loader.load();
    }
  });

  test('all German messages preserve the complete placeholder set', () {
    final regex = RegExp(r'\{\d+\}');
    List<String> slots(String s) =>
        regex.allMatches(s).map((m) => m[0]!).toList()..sort();
    for (final entry in germanMessages.entries) {
      expect(entry.value.trim(), isNotEmpty, reason: entry.key);
      expect(slots(entry.value), slots(entry.key), reason: entry.key);
    }
  });

  testWidgets(
    'locale and brightness preserve form input and persist independently',
    (tester) async {
      String? saved;
      final store = (
        read: () => saved,
        write: (String value) {
          saved = value;
        },
      );
      final requests = <String>[];
      Future<String> request(String path, String body) async {
        requests.add(path);
        if (path == 'login') {
          expect(jsonDecode(body), {'name': 'Open', 'password': 'Projects'});
          return '{"error":"invalid"}';
        }
        return '{"error":"login"}';
      }

      Widget app() => FactoryApp(appearanceStore: store, transport: request);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Open');
      await tester.enterText(find.byType(TextField).last, 'Projects');
      await switchTo(tester, 'DE');
      expect(find.text('Benutzername'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
      expect(find.text('Anmelden'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('theme-toggle')));
      await tester.pumpAndSettle();
      expect(saved, 'de-dark');
      expect(requests, ['snapshot']);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('Anmeldung fehlgeschlagen'), findsOneWidget);
      await switchTo(tester, 'EN');
      expect(find.textContaining('Sign-in failed'), findsOneWidget);
      expect(saved, 'en-dark');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Scaffold))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.byTooltip('Light theme'));
      await tester.pumpAndSettle();
      expect(saved, 'en-light');
    },
  );

  testWidgets('blocked storage keeps language active during a desktop setup', (
    tester,
  ) async {
    await tester.pumpWidget(
      FactoryApp(
        desktopSetup: true,
        appearanceStore: (
          read: () => throw StateError('read blocked'),
          write: (String value) => throw StateError('write blocked'),
        ),
        transport: (p, b) async => '{"error":"setup"}',
      ),
    );
    await tester.pumpAndSettle();
    await switchTo(tester, 'DE');
    expect(find.text('Erstes Konto einrichten'), findsOneWidget);
    expect(find.text('Passwort wiederholen'), findsOneWidget);
  });

  for (final size in [
    const Size(1440, 940),
    const Size(390, 844),
    const Size(320, 680),
  ]) {
    testWidgets('switch languages on a live board at ${size.width}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final dir = Platform.environment['FACTORY_LANGUAGE_PREVIEWS'];
      Future<void> capture(String name) async {
        if (dir == null) return;
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$dir/$name-${size.width.toInt()}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FactoryApp(
            appearanceStore: (read: () => 'invalid', write: (String value) {}),
            transport: (p, b) async {
              if (p == 'analytics') return sampleAnalytics();
              final board = jsonDecode(await fixture(p, b));
              board['tasks'][0]['title'] = 'Open';
              return jsonEncode(board);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open board'), findsOneWidget);
      await capture('en-light');
      await switchTo(tester, 'DE');
      expect(find.text('Board öffnen'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('theme-toggle')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture('de-dark');
      await tester.tap(find.text('Board öffnen'));
      await tester.pumpAndSettle();
      expect(find.text('Aufgaben'), findsWidgets);
      expect(find.text('Karten suchen'), findsOneWidget);
      await capture('board-de-dark');
      await switchTo(tester, 'EN');
      expect(find.text('Search cards'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('theme-toggle')));
      await tester.pumpAndSettle();
      await capture('board-en-light');
      if (size.width == 1440) {
        Future<void> tapText(String label) async {
          await tester.tap(find.text(label).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await tapText('Runs');
        await tester.tap(find.widgetWithText(ChoiceChip, 'Error'));
        await tester.pumpAndSettle();
        expect(find.text('2 OF 18 RUNS'), findsOneWidget);
        await capture('runs-en-light');
        await tapText('Analysis');
        expect(find.text('110 passed · 10 Error'), findsOneWidget);
        await capture('analysis-en-light');
        await switchTo(tester, 'DE');
        await tester.tap(find.byKey(const ValueKey('theme-toggle')));
        await tester.pumpAndSettle();
        expect(find.text('110 bestanden · 10 Fehler'), findsOneWidget);
        await capture('analysis-de-dark');
        await tapText('Läufe');
        await tester.tap(find.widgetWithText(ChoiceChip, 'Fehler'));
        await tester.pumpAndSettle();
        expect(find.text('2 VON 18 LÄUFEN'), findsOneWidget);
        await capture('runs-de-dark');
        expect(tester.takeException(), isNull);
      }
    });
  }
}
