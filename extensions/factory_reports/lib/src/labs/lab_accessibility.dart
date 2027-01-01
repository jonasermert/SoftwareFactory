part of '../../lab.dart';

({int count, List<int>? bounds, Uint8List pixels}) pixelDifference(
  Uint8List before,
  Uint8List after,
  int width,
) {
  _check(
    width > 0 &&
        before.length == after.length &&
        after.length % (4 * width) == 0,
  );
  int left = width, top = after.length, right = 0, bottom = 0, count = 0;
  final image = Uint8List(after.length);
  final data = ByteData.sublistView(image),
      a = ByteData.sublistView(before),
      b = ByteData.sublistView(after);
  for (var i = 0; i < after.length; i += 4) {
    final changed = a.getUint32(i) != b.getUint32(i);
    data.setUint32(i, changed ? 0xff7900ff : 0x222222ff);
    if (!changed) continue;
    count++;
    final x = i ~/ 4 % width, y = i ~/ 4 ~/ width;
    left = min(left, x);
    right = max(right, x);
    top = min(top, y);
    bottom = max(bottom, y);
  }
  return (
    count: count,
    bounds: count == 0 ? null : [left, top, right, bottom],
    pixels: image,
  );
}

// RGBA, filter type zero, one IDAT. Preserve the legacy proof bytes.
String _focusPng(int w, int h, Uint8List pixels) {
  Uint8List number(int n) =>
      (ByteData(4)..setUint32(0, n)).buffer.asUint8List();
  final output = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String tag, List<int> bytes) {
    final data = [...ascii.encode(tag), ...bytes];
    output
      ..add(number(bytes.length))
      ..add(data)
      ..add(number(archive.getCrc32(data)));
  }

  chunk('IHDR', [...number(w), ...number(h), 8, 6, 0, 0, 0]);
  final raw = BytesBuilder();
  for (var i = 0; i < pixels.length; i += w * 4) {
    raw
      ..addByte(0)
      ..add(Uint8List.sublistView(pixels, i, i + w * 4));
  }
  chunk('IDAT', archive.ZLibEncoder().encodeBytes(raw.takeBytes(), level: 6));
  chunk('IEND', []);
  return base64Encode(output.toBytes());
}

dynamic _focus(dynamic before, dynamic after) {
  if (before is _Map && after is _Map) {
    final [int width, int height] = before['size'] as List;
    _check(
      width >= 1 &&
          height >= 1 &&
          width <= 5000 &&
          height <= 5000 &&
          width * height <= 5000 &&
          _equal.equals(before['size'], after['size']) &&
          (before['widget'] as String).isNotEmpty &&
          before['widget'] == after['widget'],
    );
    Uint8List bytes(String hex) {
      final parts = hex.trim().split(RegExp(r'[ \t\n\r\f\v]+'));
      _check(
        parts.every(
          (s) => s.length.isEven && RegExp(r'^[A-Fa-f0-9]+$').hasMatch(s),
        ),
      );
      final data = parts.join();
      _check(data.length == width * height * 8);
      return Uint8List.fromList([
        for (var i = 0; i < data.length; i += 2)
          int.parse(data.substring(i, i + 2), radix: 16),
      ]);
    }

    final difference = pixelDifference(
      bytes(before['rgba']),
      bytes(after['rgba']),
      width,
    );
    return {
      'changed': difference.count,
      'bounds': difference.bounds,
      'missingFocus': difference.count == 0,
      'diffPng': _focusPng(width, height, difference.pixels),
    };
  }
  _check(before.length == after.length && before.isNotEmpty);
  return (before as List).indexed
      .where((pair) => !_equal.equals(pair.$2, after[pair.$1]))
      .length;
}

double _contrast(List fg, List bg, num alpha) {
  _check(
    alpha >= 0 &&
        alpha <= 1 &&
        fg.length == 3 &&
        bg.length == 3 &&
        [...fg, ...bg].every((v) => v is num && v >= 0 && v <= 255),
  );
  num linear(num channel) {
    final s = channel / 255;
    return s <= .04045 ? s / 12.92 : pow((s + .055) / 1.055, 2.4);
  }

  num lum(List rgb) =>
      .2126 * linear(rgb[0]) + .7152 * linear(rgb[1]) + .0722 * linear(rgb[2]);
  final b = lum(bg),
      f = lum([
        for (var i = 0; i < 3; i++) fg[i] * alpha + bg[i] * (1 - alpha),
      ]);
  return double.parse(
    ((max(b, f) + .05) / (min(b, f) + .05)).toStringAsFixed(2),
  );
}

dynamic _accessibility(int phase, _Map a) {
  switch (phase) {
    case 251:
      return [
        for (final node in a['nodes'])
          {
            for (final k in ['role', 'actions', 'enabled', 'checked'])
              if (node.containsKey(k)) k: node[k],
          },
      ];
    case 252:
      final counts = <(String, String), int>{};
      for (final [String scope, String label] in a['actions'] as List) {
        final key = (
          scope,
          label.trim().toLowerCase().replaceAll('ß', 'ss').replaceAll('ς', 'σ'),
        );
        counts[key] = (counts[key] ?? 0) + 1;
      }
      return [
        for (final e in counts.entries)
          if (e.value > 1) [e.key.$1, e.key.$2],
      ];
    case 253:
      var focus = a['initial'];
      final path = [];
      while (a['tabs'].containsKey(focus) &&
          !path.contains(focus) &&
          focus != a['exit']) {
        path.add(focus);
        focus = a['tabs'][focus];
      }
      return {
        'order': path,
        'trap': path.contains(focus),
        'reached': focus == a['exit'],
      };
    case 254:
      return _focus(a['before'], a['after']);
    case 255:
      return _contrast(a['fg'], a['bg'], a['alpha']);
    case 256:
      final size = const {'ios': 44, 'android': 48}[a['platform']]!;
      return [
        for (final r in _entries(a['rects']))
          if (min<num>(r.value[0], r.value[1]) < size) r.key,
      ];
    case 257:
      return [
        for (final r in a['nodes'])
          if (r[1] > r[2])
            {'node': r[0], 'scale': r[3], 'missing': r[1] - r[2]},
      ];
    case 258:
      final expected = a['expected'];
      final List heard = a['heard'];
      if (expected is _Map) {
        final List steps = expected['steps'];
        _check(
          expected['profile'].trim().isNotEmpty &&
              steps.isNotEmpty &&
              steps.length == heard.length,
        );
        return {
          'profile': expected['profile'],
          'results': [
            for (final (i, step) in steps.indexed)
              {
                'step': i + 1,
                'gesture': step['gesture'],
                'expected': step['label'],
                'actual': heard[i],
                'matched': heard[i] == step['label'],
              },
          ],
        };
      }
      final missing = [];
      var cursor = 0;
      for (final word in expected) {
        final next = heard.indexOf(word, cursor);
        if (next < 0) {
          missing.add(word);
        } else {
          cursor = next + 1;
        }
      }
      return missing;
    case 259:
      final evidence = (a['evidence'] as List).map(orderJson).toSet();
      return [
        for (final p in a['required'])
          for (final s in a['steps'])
            if (!evidence.contains(orderJson([p, 'device', s]))) [p, s],
      ];
    case 260:
      final groups = <String, _Map>{};
      for (final item in a['items']) {
        final g = groups[item[0]] ??= {'blocking': false, 'targets': []};
        g['blocking'] = g['blocking'] || item[2];
        if (!g['targets'].contains(item[1])) g['targets'].add(item[1]);
      }
      return [
        for (final flag in [true, false])
          for (final e in groups.entries)
            if (e.value['blocking'] == flag) [e.key, e.value],
      ];
    default:
      throw const FormatException();
  }
}
