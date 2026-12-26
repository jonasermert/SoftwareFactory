import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:factory_frame_capture/frame_capture.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<List<int>>> pixels(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final data =
          (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      return List.generate(
          image.height,
          (y) => List.generate(
              image.width, (x) => data.getUint32(4 * (y * image.width + x))));
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

void main() {
  const key = ValueKey('capture');
  Widget scene(Color color) => Center(
        child: RepaintBoundary(
          key: key,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 40,
            height: 40,
            color: color,
          ),
        ),
      );

  testWidgets(
      'stable button capture locates drift and never approves its own baseline',
      (tester) async {
    Future<List<List<int>>> render(double x) async {
      await tester.pumpWidget(MaterialApp(
          home: Center(
              child: RepaintBoundary(
                  key: key,
                  child: SizedBox(
                      width: 88,
                      height: 52,
                      child: Stack(children: [
                        Positioned(
                            left: x,
                            top: 2,
                            child: Material(
                                color: Colors.blue,
                                child: IconButton(
                                    onPressed: () {},
                                    icon: const Icon(Icons.add)))),
                      ]))))));
      await settle(tester);
      final png = (await sequence(tester, find.byKey(key), [0]))[0]!;
      return (await tester.runAsync(() => pixels(png)))!;
    }

    final before = await render(2);
    expect(await render(2), before);
    final after = await render(6);
    final changed = [
      for (var y = 0; y < before.length; y++)
        for (var x = 0; x < before[y].length; x++)
          if (before[y][x] != after[y][x]) (x: x, y: y)
    ];
    expect(changed, isNotEmpty);
    expect(changed.every((p) => p.x >= 2 && p.x < 54 && p.y >= 2 && p.y < 50),
        isTrue);
    final output = Platform.environment['FACTORY_FRAME_REPORT'];
    if (output != null) {
      const profile = {
        'renderer': 'flutter-test',
        'density': 1,
        'fonts': 'test'
      };
      File(output).writeAsStringSync(jsonEncode({
        'before': before,
        'after': after,
        'author': 'fixture',
        'maskLimit': 0.1,
        'profile': profile,
        'candidateProfile': profile
      }));
    }
  });

  testWidgets('captures start, middle and end', (tester) async {
    await tester.pumpWidget(scene(Colors.red));
    await tester.pumpWidget(scene(Colors.blue));
    final frames = await sequence(tester, find.byKey(key), [0, 100, 200]);
    expect(frames.keys, [0, 100, 200]);
    expect(frames[0], isNot(orderedEquals(frames[100]!)));
    expect(frames[100], isNot(orderedEquals(frames[200]!)));
  });

  testWidgets('full mask removes original colors', (tester) async {
    await tester.pumpWidget(scene(Colors.green));
    await tester.pumpWidget(scene(Colors.red));
    final frames = await sequence(tester, find.byKey(key), [0, 200],
        masks: [const Rect.fromLTWH(0, 0, 40, 40)]);
    expect(frames[0], orderedEquals(frames[200]!));
    final png = frames[0]!;
    final decoded = await tester.runAsync(() => pixels(png));
    expect(decoded!.expand((row) => row), everyElement(0x000000ff));
    final chunks = <String>[];
    for (int i = 8; i < png.length;) {
      final length = ByteData.sublistView(png).getUint32(i);
      chunks.add(ascii.decode(png.sublist(i + 4, i + 8)));
      i += length + 12;
    }
    expect(
        chunks,
        isNot(anyOf(contains('tEXt'), contains('zTXt'), contains('iTXt'),
            contains('eXIf'))));
  });

  testWidgets('unbounded animation cannot hang a capture', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(child: CircularProgressIndicator()),
    ));
    try {
      await settle(tester, limit: 3);
      fail('A busy indicator must not settle');
    } on StateError catch (error) {
      expect(error.message, 'Frame limit exceeded');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  });
}
