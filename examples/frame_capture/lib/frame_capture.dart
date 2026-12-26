import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> settle(WidgetTester tester, {int limit = 60}) async {
  if (limit < 1 || limit > 600) throw ArgumentError.value(limit);
  for (var i = 0; i < limit; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (!tester.binding.hasScheduledFrame) return;
  }
  throw StateError('Frame limit exceeded');
}

/// Rectangles use logical pixels. Only the opaque, composited PNG is returned.
Future<Uint8List> capture(WidgetTester tester, Finder finder,
    {List<ui.Rect> masks = const []}) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(finder);
  final source = await boundary.toImage(pixelRatio: 1);
  try {
    final bounds = ui.Rect.fromLTWH(
      0,
      0,
      source.width.toDouble(),
      source.height.toDouble(),
    );
    for (final rect in masks) {
      if (!rect.isFinite || rect.isEmpty || rect.intersect(bounds) != rect) {
        throw ArgumentError.value(rect);
      }
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImage(source, ui.Offset.zero, ui.Paint());
    final replace = ui.Paint()
      ..color = const ui.Color(0xff000000)
      ..isAntiAlias = false
      ..blendMode = ui.BlendMode.src;
    for (final rect in masks) {
      canvas.drawRect(
          ui.Rect.fromLTRB(
            rect.left.floorToDouble(),
            rect.top.floorToDouble(),
            rect.right.ceilToDouble(),
            rect.bottom.ceilToDouble(),
          ),
          replace);
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(source.width, source.height);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('PNG encoding failed');
        return bytes.buffer
            .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  } finally {
    source.dispose();
  }
}

/// Call after pumping the initial widget. No settling between these frames.
Future<Map<int, Uint8List>> sequence(
  WidgetTester tester,
  Finder finder,
  List<int> times, {
  List<ui.Rect> masks = const [],
}) async {
  final frames = <int, Uint8List>{};
  var elapsed = 0;
  for (final time in times) {
    if (time < elapsed || frames.containsKey(time)) {
      throw ArgumentError('Expected strictly increasing timestamps');
    }
    await tester.pump(Duration(milliseconds: time - elapsed));
    final bytes =
        await tester.runAsync(() => capture(tester, finder, masks: masks));
    if (bytes == null) throw StateError('Missing frame');
    frames[time] = bytes;
    elapsed = time;
  }
  return frames;
}
