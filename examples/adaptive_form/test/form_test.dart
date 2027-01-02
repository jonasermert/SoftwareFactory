import 'dart:io';

import 'package:factory_adaptive_form/form.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget view(
  Language language, {
  bool reduced = false,
  bool pseudo = false,
  ValueChanged<Order>? save,
}) => MaterialApp(
  locale: Locale(language.name),
  supportedLocales: Language.values.map((l) => Locale(l.name)),
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: reduced, textScaler: TextScaler.linear(2)),
      child: RepaintBoundary(
        key: const ValueKey('form'),
        child: AdaptiveForm(language: language, pseudo: pseudo, onSave: save),
      ),
    ),
  ),
);

void screen(WidgetTester t, Size size) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(() async {
    final font = FontLoader('Geist')
      ..addFont(
        File('../../apps/factory_windows/assets/fonts/Geist.ttf')
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)),
      );
    await font.load();
  });
  testWidgets(
    'a modal must allow escape and restore the trigger after key traversal',
    (t) async {
      for (final trap in [false, true]) {
        final trigger = FocusNode();
        await t.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  focusNode: trigger,
                  autofocus: true,
                  onPressed: () => showDialog<void>(
                    context: context,
                    barrierDismissible: !trap,
                    builder: (dialog) => AlertDialog(
                      title: const Text('Choose'),
                      actions: [
                        TextButton(
                          autofocus: true,
                          onPressed: () {},
                          child: const Text('First'),
                        ),
                        TextButton(onPressed: () {}, child: const Text('Last')),
                      ],
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        expect(Focus.of(t.element(find.text('Last'))).hasFocus, isTrue);
        await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await t.pump();
        expect(Focus.of(t.element(find.text('First'))).hasFocus, isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog).evaluate().isNotEmpty, trap);
        expect(trigger.hasFocus, !trap);
        await t.pumpWidget(const SizedBox.shrink());
        trigger.dispose();
      }
    },
  );

  testWidgets('system reduced motion overrides spacing animation', (t) async {
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pumpWidget(const MaterialApp(home: AdaptiveForm()));
    await t.pumpAndSettle();
    Duration duration() => t
        .widget<AnimatedPadding>(find.byKey(const ValueKey('insets')))
        .duration;
    expect(duration(), const Duration(milliseconds: 200));
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await t.pumpAndSettle();
    expect(duration(), Duration.zero);
  });

  testWidgets('expanded pseudo labels golden', (t) async {
    screen(t, const Size(360, 780));
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Geist'),
        home: const RepaintBoundary(
          key: ValueKey('golden'),
          child: AdaptiveForm(german: true, pseudo: true),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(TextButton));
    await t.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('golden')),
      matchesGoldenFile('goldens/long-labels.png'),
    );
  });

  final title = find.byKey(const ValueKey('title'));
  final total = find.byKey(const ValueKey('total'));
  final field = find.byType(TextField);
  final submit = find.byType(TextButton);

  testWidgets(
    'phone rotation, split tablet and continuous desktop resize preserve draft and focus',
    (t) async {
      screen(t, const Size(320, 740));
      await t.pumpWidget(view(Language.en));
      await t.pumpAndSettle();
      await t.enterText(field, 'Draft');
      final node = t.widget<TextField>(field).focusNode!;
      for (final size in [
        const Size(320, 740),
        const Size(740, 320),
        const Size(512, 900),
        const Size(1024, 900),
        for (var w = 624; w >= 576; w--) Size(w.toDouble(), 730),
      ]) {
        t.view.physicalSize = size;
        await t.pump(const Duration(milliseconds: 16));
        expect(node.hasFocus, isTrue, reason: '$size');
        expect(t.widget<TextField>(field).focusNode, same(node));
        expect(find.text('Draft'), findsOneWidget);
        expect(
          t.getTopLeft(total).dy == t.getTopLeft(title).dy,
          size.width >= 600,
        );
        expect(t.takeException(), isNull);
      }
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(t.widget<TextButton>(submit).focusNode!.hasFocus, isTrue);
      await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await t.pump();
      expect(node.hasFocus, isTrue);
    },
  );

  testWidgets(
    'the same order survives English, German and Arabic RTL navigation',
    (t) async {
      screen(t, const Size(960, 720));
      final orders = <Order>[];
      for (final l in Language.values) {
        await t.pumpWidget(view(l, save: orders.add));
        await t.pumpAndSettle();
        if (l == Language.en) await t.enterText(field, 'München · ٢');
        expect(find.text('München · ٢'), findsOneWidget);
        expect(find.text(l.total), findsOneWidget);
        expect(
          t.getCenter(field).dx > t.getCenter(submit).dx,
          l == Language.ar,
        );
        await t.tap(field);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        expect(t.widget<TextButton>(submit).focusNode!.hasFocus, isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(orders.length, l.index + 1);
        expect(orders.last, (note: 'München · ٢', cents: 1250));
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'long pseudo labels wrap and the complete error remains reachable at 200 percent',
    (t) async {
      screen(t, const Size(320, 740));
      await t.pumpWidget(view(Language.de, reduced: true, pseudo: true));
      await t.pumpAndSettle();
      await t.tap(submit);
      await t.pumpAndSettle();
      final error = find.byKey(const ValueKey('error'));
      expect(find.textContaining('vollständigen'), findsOneWidget);
      expect(t.renderObject<RenderParagraph>(error).didExceedMaxLines, isFalse);
      expect(t.getSize(title).height, greaterThan(40));
      await t.ensureVisible(submit);
      await t.pumpAndSettle();
      expect(t.getBottomRight(submit).dy, lessThanOrEqualTo(740));
      expect(
        t
            .widget<AnimatedPadding>(find.byKey(const ValueKey('insets')))
            .duration,
        Duration.zero,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(
        const MaterialApp(
          home: SizedBox(
            width: 100,
            child: Text(
              'This validation error is deliberately truncated',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
      expect(
        t
            .renderObject<RenderParagraph>(find.textContaining('deliberately'))
            .didExceedMaxLines,
        isTrue,
      );
    },
  );
}
