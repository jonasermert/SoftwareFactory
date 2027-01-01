part of '../../lab.dart';

List _codec(_Map dart, _Map native) {
  final issues = <String>[];
  void compare(String path, dynamic x, dynamic y) {
    if (x.runtimeType != y.runtimeType) {
      issues.add('$path:type');
      return;
    }
    if (x is _Map) {
      final _Map other = y;
      for (final k in {...x.keys, ...other.keys}.sorted()) {
        if (!other.containsKey(k)) {
          issues.add('$path.$k:missing');
        } else if (!x.containsKey(k)) {
          issues.add('$path.$k:extra');
        } else {
          compare('$path.$k', x[k], other[k]);
        }
      }
    } else if (x is List) {
      if (x.length != y.length) {
        issues.add('$path:length');
        return;
      }
      for (final (i, value) in x.indexed) {
        compare('$path[$i]', value, y[i]);
      }
    } else if (x != y) {
      issues.add('$path:value');
    }
  }

  for (final key in ['args', 'reply']) {
    if (!native.containsKey(key)) {
      issues.add('$key:missing');
    } else if (dart[key] is _Map) {
      compare(key, dart[key], native[key]);
    } else if (orderJson(dart[key]) != orderJson(native[key])) {
      issues.add(key);
    }
  }
  return issues;
}

Uint8List _hexBytes(String text) {
  final parts = text.trim().split(RegExp(r'[ \t\n\r\f\v]+'));
  _check(
    parts.every(
      (v) => v.length.isEven && RegExp(r'^[a-fA-F0-9]*$').hasMatch(v),
    ),
  );
  final joined = parts.join();
  return Uint8List.fromList([
    for (var i = 0; i < joined.length; i += 2)
      int.parse(joined.substring(i, i + 2), radix: 16),
  ]);
}

dynamic _capture(dynamic data) {
  if (data is _Map) {
    final state = _capture(data['next']);
    return {
      'status': state,
      'preview': ['cancel', 'invalid'].contains(state)
          ? data['previous']
          : state,
    };
  }
  if (data == null) return 'cancel';
  final bytes = _hexBytes(data);
  bool prefix(List<int> magic) =>
      const IterableEquality<int>().equals(bytes.take(magic.length), magic);
  return prefix([137, 80, 78, 71, 13, 10, 26, 10])
      ? 'png'
      : prefix([255, 216, 255])
      ? 'jpeg'
      : 'invalid';
}

_Map _contract(_Map dart, _Map before, _Map after) {
  if (dart.containsKey('platforms'))
    return {
      for (final e in _entries(dart['platforms']))
        e.key: _contract(e.value, before[e.key] ?? {}, after[e.key] ?? {}),
    };
  return {
    for (final e in dart.entries)
      if (!_equal.equals(before[e.key], e.value) ||
          !_equal.equals(after[e.key], e.value))
        e.key: [before[e.key], after[e.key]],
  };
}

dynamic _channels(int phase, _Map a) {
  switch (phase) {
    case 361:
      return [
        for (final e in _entries(a['calls']))
          for (final platform in e.value)
            if (!(a['registered'][platform] ?? []).contains(e.key))
              [e.key, platform],
      ];
    case 362:
      return _codec(a['dart'], a['native']);
    case 363:
      if (a['scenario'] == 'MissingPluginException')
        return {'error': 'unavailable', 'result': null, 'fallback': 'manual'};
      return {
        'error': const {
          'denied': 'permission_denied',
          'cancel': 'cancelled',
          'missing': 'unavailable',
        }[a['scenario']]!,
        'result': null,
      };
    case 364:
      final live = <String>{}, counts = <String, int>{}, bad = <int>[];
      for (final (i, row) in (a['events'] as List).indexed) {
        final String k = row[0];
        final event = row[1];
        if (event == 'listen' && live.add(k)) continue;
        if (event == 'cancel' && live.remove(k)) continue;
        if (event == 'data' && live.contains(k)) {
          counts[k] = (counts[k] ?? 0) + 1;
        } else {
          bad.add(i);
        }
      }
      return {'leaks': live.sorted(), 'counts': counts, 'invalid': bad};
    case 365:
      const state = {
        'ask': {'deny': 'denied', 'allow': 'granted'},
        'denied': {'block': 'blocked', 'allow': 'granted', 'deny': 'denied'},
        'blocked': {'settings_grant': 'granted', 'settings_back': 'blocked'},
      };
      final trace = ['ask'];
      for (final action in a['actions']) trace.add(state[trace.last]![action]!);
      return trace;
    case 366:
      return _capture(a['hex_bytes']);
    case 367:
      final track = List.of(a['track'] as List);
      track.sort((x, y) {
        for (var i = 0; i < 4; i++) {
          final int c = x[i].compareTo(y[i]);
          if (c != 0) return c;
        }
        return 0;
      });
      return [
        for (final r in track)
          if (r[1].abs() <= 90 && r[2].abs() <= 180 && r[3] >= 0)
            {'time': r[0], 'lat': r[1], 'lon': r[2], 'accuracy': r[3]},
      ];
    case 368:
      final seen = <dynamic>{};
      return [
        for (final row in a['messages'])
          if (seen.add(row[0]))
            [
              row[0],
              const {
                'foreground': 'onMessage',
                'background': 'backgroundHandler',
                'cold': 'getInitialMessage',
              }[row[1]]!,
            ],
      ];
    case 369:
      return _contract(a['dart'], a['before'], a['after']);
    case 370:
      final out = <String, _Map>{};
      for (final row in a['runs']) {
        final buckets = out[row[0]] ??= {
          'fake': [],
          'emulator': [],
          'hardware': [],
        };
        buckets[row[1]].add(row[2]);
      }
      return out;
    default:
      throw const FormatException();
  }
}
