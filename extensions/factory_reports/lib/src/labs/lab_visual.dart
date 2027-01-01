part of '../../lab.dart';

_Map _edges(List before, List after) {
  _check(before.isNotEmpty && before.length == after.length);
  final List a = before.first is List ? before : [before],
      b = before.first is List ? after : [after];
  final int width = a.first.length;
  _check(
    width > 0 && [...a, ...b].every((r) => r is List && r.length == width),
  );
  var changed = 0, shifted = false;
  for (var y = 0; y < a.length; y++) {
    for (var x = 0; x < width; x++) {
      final p = a[y][x], q = b[y][x];
      if (!_equal.equals(p, q)) changed++;
      if (x > 0 &&
              _equal.equals(p, a[y][x - 1]) != _equal.equals(q, b[y][x - 1]) ||
          y > 0 &&
              _equal.equals(p, a[y - 1][x]) != _equal.equals(q, b[y - 1][x]))
        shifted = true;
    }
  }
  return {'changed': changed, 'edgeShift': shifted};
}

List _redact(List pixels, List regions) {
  _check(pixels.isNotEmpty && pixels.first.isNotEmpty);
  final width = pixels.first.length;
  final copy = <List<int>>[];
  for (final row in pixels) {
    _check(
      row.length == width &&
          (row as List).every((n) => n is int && n >= 0 && n <= 0xffffffff),
    );
    copy.add(List<int>.from(row));
  }
  for (final [int x, int y, int w, int h] in regions) {
    _check(
      x >= 0 &&
          y >= 0 &&
          w > 0 &&
          h > 0 &&
          y + h <= copy.length &&
          x + w <= width,
    );
    for (var i = y; i < y + h; i++) copy[i].fillRange(x, x + w, 0);
  }
  return copy;
}

dynamic _visual(int phase, _Map a) {
  switch (phase) {
    case 311:
      final _Map x = a['base'], y = a['head'];
      return {...x.keys, ...y.keys}
          .where(
            (k) =>
                !x.containsKey(k) ||
                !y.containsKey(k) ||
                !_equal.equals(x[k], y[k]),
          )
          .sorted();
    case 312:
      final List frames = a['frames'];
      for (var i = 1; i < min<int>(a['limit'], frames.length); i++) {
        if (_equal.equals(frames[i], frames[i - 1])) return i;
      }
      return 'timeout';
    case 313:
      final bounds = a['bounds'];
      if (bounds is _Map &&
          ((bounds['widget'] ?? '').isEmpty ||
              (bounds['size'] ?? []).length != 2))
        return false;
      final [x, y, w, h] = (bounds is _Map ? bounds['rect'] : bounds) as List;
      if (bounds is _Map &&
          (x + w > bounds['size'][0] || y + h > bounds['size'][1]))
        return false;
      return a['reason'].trim().isNotEmpty &&
          _equal.equals(bounds, a['reference']) &&
          x >= 0 &&
          y >= 0 &&
          w > 0 &&
          h > 0;
    case 314:
      return _edges(a['before'], a['after']);
    case 315:
      final List logical = a['logical'], physical = a['physical'];
      final num ratio = a['ratio'];
      return logical.length == 2 &&
          physical.length == 2 &&
          [...logical, ...physical, ratio].every((v) => v > 0) &&
          _equal.equals([
            for (final v in logical) (v * ratio + 0.5).floor(),
          ], physical);
    case 316:
      final List frames = a['frames'];
      dynamic nearest(num t) {
        final chosen = frames.reduce(
          (p, q) => (p[0] - t).abs() <= (q[0] - t).abs() ? p : q,
        );
        return (chosen[0] - t).abs() <= a['tolerance'] ? chosen[1] : null;
      }
      return [for (final t in a['at']) nearest(t)];
    case 317:
      final [x, y] = a['point'] as List;
      return [
        for (final r in a['rects'])
          if (r[1] <= x && x < r[1] + r[3] && r[2] <= y && y < r[2] + r[4])
            r[0],
      ];
    case 318:
      return _redact(a['pixels'], a['regions']);
    case 319:
      return a['current'] == a['approved'] &&
          [
            a['current'],
            a['reviewer'],
            a['decision'],
          ].every((s) => s is String && s.trim().isNotEmpty);
    case 320:
      bool present(dynamic v) =>
          v != null &&
          v != false &&
          v != 0 &&
          v != '' &&
          !(v is List && v.isEmpty) &&
          !(v is Map && v.isEmpty);
      final List history = a['history'];
      return {
        'first': history
            .where((e) => present(e[1]) && !_equal.equals(e[1], a['reference']))
            .map((r) => r[0])
            .firstOrNull,
        'missing': [
          for (final r in history)
            if (!present(r[1])) r[0],
        ],
      };
    default:
      throw const FormatException();
  }
}
