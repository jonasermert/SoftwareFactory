part of '../../lab.dart';

_Map _sessionCounts(List old, dynamic updated) {
  Map<String, int> counts(List rows) {
    final values = <String, Set>{};
    for (final r in rows) {
      (values[r[0]] ??= {}).add(r[1]);
    }
    return values.map((k, v) => MapEntry(k, v.length));
  }

  final detailed = updated is _Map;
  final int minimum = detailed ? updated['minimum'] : 1;
  _check(minimum > 0);
  final x = counts(old), y = counts(detailed ? updated['rows'] : updated);
  final out = <String, dynamic>{};
  for (final key in {...x.keys, ...y.keys}.sorted()) {
    final previous = x[key] ?? 0, current = y[key] ?? 0;
    out[key] = detailed
        ? {
            'previous': previous,
            'current': current,
            'delta': current - previous,
            'uncertain': min(current, previous) < minimum,
          }
        : current - previous;
  }
  return out;
}

dynamic _synthetic(dynamic value) => switch (value) {
  String() => 'sample',
  int() => 1,
  double() => 1.0,
  bool() => false,
  List() => [],
  Map() => {},
  _ => null,
};
int _byRow(dynamic a, dynamic b) {
  if (a is! List || b is! List) return a.compareTo(b);
  for (var i = 0; i < min(a.length, b.length); i++) {
    final int cmp = _byRow(a[i], b[i]);
    if (cmp != 0) return cmp;
  }
  return a.length.compareTo(b.length);
}

dynamic _incident(int phase, _Map a) {
  switch (phase) {
    case 461:
      final out = <_Map>[];
      for (final line in _lines(a['raw'])) {
        if (line.trim().isEmpty) continue;
        final row = decodeUniqueJson(line);
        final fields = <String, dynamic>{
          for (final k in ['version', 'platform', 'error'])
            if (row[k] is String) k: row[k],
        };
        if ((fields['version'] ?? '').trim().isEmpty)
          fields.addAll({'version': null, 'assigned': false});
        out.add(fields);
      }
      return out;
    case 462:
      return [
        for (final r in a['available'])
          if (_present(r[0]) && r[0] == a['build']) r[1],
      ];
    case 463:
      _check(_present(a['build']) && a['build'] == a['symbol_build']);
      return [
        for (final address in a['addresses'])
          (a['table'][address] ?? 'unknown')
              .replaceAll('\\', '/')
              .split('/')
              .last
              .split('?')
              .first,
      ];
    case 464:
      final error = (a['error'] as String).replaceAll(
        RegExp(r'\b(user_?id|uid)\s*[:=]\s*[^,;\s]+', caseSensitive: false),
        'user_id=?',
      );
      final frames = [
        for (final line in _strings(a['frames']))
          line
              .split('?')
              .first
              .replaceAll('\\', '/')
              .split('/')
              .last
              .replaceFirst(RegExp(r'(:[0-9]+)+$'), ''),
      ];
      return _digestJson([error, a['component'], frames]);
    case 465:
      return _sessionCounts(a['old'], a['new']);
    case 466:
      final num frame = a['first_frame'], interactive = a['interactive'];
      _check(frame >= 0 && frame <= interactive);
      return [
        for (final t in a['times'])
          t < frame
              ? 'init'
              : t < interactive
              ? 'render'
              : 'interaction',
      ];
    case 467:
      return {
        'sdk': a['sdk'],
        'fixture': {
          for (final e in _entries(a['fields'])) e.key: _synthetic(e.value),
        },
      };
    case 468:
      final List b = a['before'], c = a['after'];
      return _present(a['case']) &&
          a['case'] == b[0] &&
          b[0] == c[0] &&
          b[1] == c[1] &&
          b[2] == 'failure' &&
          c[2] == 'success';
    case 469:
      return [
        for (final e in a['events'])
          {
            'event': e[0],
            'near': (e[1] - a['incident']).abs() <= a['window'],
            'confirmed': a['confirmed'].contains(e[0]),
          },
      ];
    case 470:
      final List rows = a['actions'];
      final detailed = rows.any((r) => r.length == 4);
      final actions = [
        for (final r in rows)
          if (!detailed || r.length == 3 || r[3] != 'done') r.sublist(0, 3),
      ];
      return {
        'timeline': List.of(a['events'] as List)..sort(_byRow),
        'tasks': actions,
        'unowned': [
          for (final gap in a['gaps'])
            if (!actions.any(
              (r) => r[0] == gap && _present(r[1]) && _present(r[2]),
            ))
              gap,
        ],
        if (detailed)
          'pending': [
            for (final r in actions)
              if (_present(r[2])) r[2],
          ],
      };
    default:
      throw const FormatException();
  }
}
