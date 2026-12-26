// Copy to test/ and invoke inside testWidgets with a fresh view per case.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> probeLayout(
  WidgetTester tester,
  Widget Function() view,
  Map<String, Finder> controls, {
  required int width,
  required int scale,
  required Brightness brightness,
  required bool landscape,
}) async {
  final semantics = tester.ensureSemantics();
  addTearDown(semantics.dispose);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(
    width.toDouble(),
    width * (landscape ? 0.65 : 1.6),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale.toDouble())),
        child: child!,
      ),
      home: view(),
    ),
  );
  await tester.pumpAndSettle();
  final error = tester.takeException();
  if (error != null && !error.toString().contains('overflowed')) throw error;
  final nodes = <Map<String, Object>>[];
  if (error != null) {
    nodes.add({
      'location': 'RenderFlex',
      'interactive': false,
      'overflow': true,
    });
  }
  final traversal = tester.allElements.toList();
  for (final item in controls.entries) {
    final rect = tester.getRect(item.value);
    final node = tester.getSemantics(item.value);
    final element = tester.element(item.value);
    // Structural order is a hint. Check real Tab navigation separately.
    final order = traversal.indexOf(element);
    nodes.add({
      'location': item.key,
      'label': node.label,
      'width': rect.width,
      'height': rect.height,
      'interactive': true,
      'focus': order,
      'overflow':
          rect.left < 0 ||
          rect.top < 0 ||
          rect.right > tester.view.physicalSize.width ||
          rect.bottom > tester.view.physicalSize.height,
    });
  }
  debugPrint(jsonEncode({'nodes': nodes}), wrapWidth: null);
}
