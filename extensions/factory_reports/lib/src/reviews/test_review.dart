part of '../../lab.dart';

DateTime _eventInstant(String raw) {
  _zoneTime(raw, 'UTC');
  return DateTime.parse(raw);
}

_Map deviceReservations(_Map data) {
  final devices = <String, _Map>{},
      dirty = <String>{},
      busy = <String, (String, DateTime)>{};
  for (final d in data['devices']) {
    final String alias = d['alias'];
    _check(alias.isNotEmpty && !devices.containsKey(alias), 'duplicate device');
    devices[alias] = d;
  }
  DateTime? previous;
  final reserved = <int>[], blocked = <_Map>[];
  for (final (i, event) in (data['events'] as List).indexed) {
    final t = _eventInstant(event['at']);
    _check(previous == null || !t.isBefore(previous), 'unsorted events');
    previous = t;
    final String alias = event['alias'];
    final device = devices[alias]!;
    if (busy.containsKey(alias) && !busy[alias]!.$2.isAfter(t)) {
      busy.remove(alias);
      dirty.add(alias);
    }
    String? reason;
    switch (event['action']) {
      case 'reserve':
        final end = _eventInstant(event['until']);
        _check(end.isAfter(t) && _present(event['job']));
        if (device['approved'] != true) {
          reason = 'unapproved';
        } else if (dirty.contains(alias)) {
          reason = 'recheck';
        } else if (busy.containsKey(alias)) {
          reason = 'busy';
        } else if (device['api'] < event['minApi'] ||
            !device['abis'].contains(event['abi'])) {
          reason = 'incompatible';
        } else {
          busy[alias] = (event['job'] as String, end);
          reserved.add(i);
        }
      case 'failure' || 'finish':
        if (!busy.containsKey(alias) || busy[alias]!.$1 != event['job']) {
          reason = 'stale';
        } else {
          dirty.add(alias);
          busy.remove(alias);
        }
      case 'clean':
        if (busy.containsKey(alias) || event['verified'] != true) {
          reason = 'unverified';
        } else {
          dirty.remove(alias);
        }
      default:
        throw const FormatException('unknown event');
    }
    if (reason != null) blocked.add({'event': i, 'reason': reason});
  }
  return {
    'reservedEvents': reserved,
    'blocked': blocked,
    'busy': busy.length,
    'recheck': dirty.length,
  };
}

_Map layoutSession(_Map data) {
  final _Map pages = data['pages'];
  final previous = <String, _Map>{}, report = <_Map>[];
  for (final _Map frame in data['frames']) {
    final String route = frame['route'];
    final num width = frame['width'],
        scale = frame['textScale'] ?? 1,
        column = pages[route]['minColumn'];
    _check(width > 0 && scale > 0 && column > 0);
    final gap = frame['hinge'];
    var panes = <num>[width];
    if (gap != null) {
      final [num start, num end] = gap as List;
      _check(start > 0 && start <= end && end < width, 'invalid hinge');
      panes = [start, width - end];
    }
    final minimum = column * max(scale, 1);
    final columns = panes.fold<int>(0, (n, w) => n + max(1, w ~/ minimum));
    final issues = <String>[], prior = previous[route];
    if (prior != null && !_present(frame['reset'])) {
      for (final key in ['focus', 'fields', 'scroll']) {
        if (!frame.containsKey(key) || !prior.containsKey(key)) {
          issues.add('$key.unknown');
        } else if (key == 'scroll') {
          final num target = min<num>(
            prior[key],
            frame['maxScroll'] ?? prior[key],
          );
          if ((frame[key] - target).abs() > 1) issues.add('scroll.changed');
        } else if (!_equal.equals(frame[key], prior[key])) {
          issues.add('$key.changed');
        }
      }
    }
    if (frame.containsKey('columns') && frame['columns'] != columns)
      issues.add('columns');
    for (final item in frame['widgets']) {
      final num x = item['left'], w = item['width'];
      _check(w >= 0);
      if (x < 0 || x + w > width || (item['overflow'] ?? 0) > 0)
        issues.add("${item['path']}.overflow");
      if (gap != null && x < gap[1] && x + w > gap[0])
        issues.add("${item['path']}.hinge");
    }
    report.add({
      'route': route,
      'panes': panes,
      'columns': columns,
      'issues': issues,
    });
    previous[route] = frame;
  }
  return {
    'frames': report,
    'missing': pages.keys.where((s) => !previous.containsKey(s)).sorted(),
  };
}

_Map suiteStability(_Map data) {
  final minimum = data['minimum'];
  _check(minimum is int && minimum >= 2);
  final day = _date(data['date']);
  final groups = <(String, String, String, String, String), List<String>>{},
      timeouts = <String, int>{};
  final seen = <String>{},
      order = <_Map>[],
      leaks = <_Map>[],
      files = <(String, String), Set<String>>{};
  for (final row in data['runs']) {
    final String id = row['id'];
    _check(id.isNotEmpty && seen.add(id) && row['seed'] is int);
    final random = _FixtureRandom(row['seed']);
    final sequence = List.of(row['order'] as List);
    for (var i = sequence.length - 1; i > 0; i--) {
      final j = random.below(i + 1);
      final v = sequence[i];
      sequence[i] = sequence[j];
      sequence[j] = v;
    }
    order.add({
      'id': id,
      'original': row['order'],
      'seed': row['seed'],
      'shuffled': sequence,
      'reverse': (row['order'] as List).reversed.toList(),
    });
    for (final e in _entries(row['writes'] ?? <String, dynamic>{})) {
      for (final String path in e.value) (files[(id, path)] ??= {}).add(e.key);
    }
    for (final [test, timers, streams] in row['open'] ?? []) {
      if (_present(timers) || _present(streams))
        leaks.add({
          'run': id,
          'test': test,
          'timers': timers,
          'streams': streams,
        });
    }
    for (final e in _entries(row['results'])) {
      _check(
        [
          'passed',
          'assertion',
          'infrastructure',
          'timeout',
          'skipped',
        ].contains(e.value),
      );
      if (e.value == 'timeout')
        timeouts.update(row['host'], (n) => n + 1, ifAbsent: () => 1);
      (groups[(
                e.key,
                row['commit'] as String,
                row['sdk'] as String,
                row['platform'] as String,
                row['fixture'] as String,
              )] ??=
              [])
          .add(e.value);
    }
  }
  final reports = <_Map>[];
  for (final key in groups.keys.sorted(
    (a, b) => _lexical(
      [a.$1, a.$2, a.$3, a.$4, a.$5],
      [b.$1, b.$2, b.$3, b.$4, b.$5],
    ),
  )) {
    final (test, commit, sdk, platform, fixture) = key;
    final results = groups[key]!;
    final usable = results
        .where((v) => v == 'passed' || v == 'assertion')
        .toList();
    final until = data['quarantine']?[test];
    reports.add({
      'test': test,
      'commit': commit,
      'sdk': sdk,
      'platform': platform,
      'fixture': fixture,
      'sample': usable.length,
      'small': usable.length < minimum,
      'unstable': usable.toSet().length > 1,
      'excluded': results.length - usable.length,
      'quarantine': _present(until) && !day.isAfter(_date(until)),
      'consecutivePasses':
          results.length >= minimum &&
          results.reversed.take(minimum).every((s) => s == 'passed'),
    });
  }
  return {
    'order': order,
    'groups': reports,
    'timeouts': timeouts,
    'leaks': leaks,
    'shared': [
      for (final e in files.entries)
        if (e.value.length > 1)
          {'run': e.key.$1, 'path': e.key.$2, 'suites': e.value.sorted()},
    ],
  };
}

int _lexical(List<String> first, List<String> second) {
  for (var i = 0; i < min(first.length, second.length); i++) {
    final comparison = first[i].compareTo(second[i]);
    if (comparison != 0) return comparison;
  }
  return first.length.compareTo(second.length);
}

_Map flutterSelection(_Map data) {
  String relative(String path) {
    String normalize(String s) {
      final value = s.replaceAll('\\', '/');
      _check(!value.split('/').contains('..'), 'outside project');
      return p.posix.normalize(value);
    }

    var name = normalize(path);
    if (name.startsWith('/') || name.contains(':')) {
      final root = normalize(data['root']);
      final prefix = root.endsWith('/') ? root : '$root/';
      _check(name.startsWith(prefix), 'outside project');
      name = name.substring(prefix.length);
    }
    _check(name.isNotEmpty && name != '.' && !name.startsWith('/'));
    return name;
  }

  List<String> coveredFiles(String raw) {
    final set = <String>{};
    String? file;
    for (final line in const LineSplitter().convert(raw)) {
      if (line.startsWith('SF:')) {
        file = relative(line.substring(3));
      } else if (line.startsWith('DA:') &&
          file != null &&
          int.parse(line.split(',')[1]) > 0) {
        set.add(file);
      } else if (line == 'end_of_record') {
        file = null;
      }
    }
    return set.sorted();
  }

  final ids = <Object, String>{}, failures = <String>{}, completed = <String>{};
  for (final event in data['events']) {
    if (event['type'] == 'testStart') {
      final item = event['test'];
      if (_present(item['hidden'])) continue;
      _check(!ids.containsKey(item['id']), 'duplicate test id');
      ids[item['id']] = "${item['suiteID']}:${item['id']}";
    }
    if (event['type'] == 'testDone' &&
        ids.containsKey(event['testID']) &&
        !_present(event['skipped'])) {
      final key = ids[event['testID']]!;
      completed.add(key);
      if (event['result'] != 'success') failures.add(key);
    }
  }
  final tests = ids.values.toSet();
  final covered = {
    for (final e in _entries(data['coverage']))
      if (tests.contains(e.key)) e.key: coveredFiles(e.value),
  };
  final changed = _strings(data['changed']).map(relative).toList();
  final reasons = [
    if (tests.isEmpty || !completed.containsAll(tests)) 'incomplete',
    if (data['commit'] != data['coverageCommit'] || !_present(data['commit']))
      'revision',
    if (tests.any((key) => !_present(covered[key]))) 'coverage',
    if (changed.any(
      (file) =>
          _strings(data['critical']).any((pattern) => _wildcard(file, pattern)),
    ))
      'critical',
    if (_present(data['dynamic'])) 'dynamic',
  ];
  var selected = reasons.isEmpty
      ? _affected(changed, data['imports'], covered).cast<String>().toSet()
      : tests;
  if (changed.isNotEmpty && selected.isEmpty) {
    reasons.add('unmapped');
    selected = tests;
  }
  final missed = failures.difference(selected);
  return {
    'commit': data['commit'],
    'tests': tests.sorted(),
    'coverage': covered,
    'selected': selected.sorted(),
    'fullReasons': reasons,
    'missed': missed.sorted(),
    'forceNext': missed.isNotEmpty || reasons.isNotEmpty,
    'recall': failures.isEmpty
        ? null
        : failures.intersection(selected).length / failures.length,
  };
}

_Map goldenRegions(_Map data) {
  final List before = data['before'],
      after = data['after'],
      masks = data['masks'] ?? [];
  final _Map profile = data['profile'];
  _check(
    ['fonts', 'renderer', 'density'].every((k) => _present(profile[k])) &&
        _equal.equals(profile, data['candidateProfile']),
    'incompatible rendering profiles',
  );
  _check(before.isNotEmpty && before.length == after.length);
  final int w = before.first.length, h = before.length;
  _check(
    w > 0 &&
        w * h <= 4000000 &&
        [...before, ...after].every((r) => r.length == w),
    'image geometry',
  );
  final num limit = data['maskLimit'];
  _check(limit >= 0 && limit < 1);
  final flags = Uint8List(w * h);
  var masked = 0;
  for (final box in masks) {
    final [int x, int y, int width, int height] = box['rect'] as List;
    _check(
      box['reason'].trim().isNotEmpty &&
          x >= 0 &&
          y >= 0 &&
          width > 0 &&
          height > 0 &&
          width <= w - x &&
          height <= h - y,
    );
    _check(width * height <= limit * w * h);
    for (var j = y; j < y + height; j++) {
      for (var i = x; i < x + width; i++) {
        final pos = j * w + i;
        if (flags[pos] != 1) {
          flags[pos] = 1;
          _check(++masked <= limit * w * h, 'combined masks exceed limit');
        }
      }
    }
  }
  final sanitized = [for (final List row in after) List.of(row)];
  for (var i = 0; i < flags.length; i++) {
    final y = i ~/ w, x = i % w;
    if (flags[i] == 1) {
      sanitized[y][x] = before[y][x];
    } else if (!_equal.equals(before[y][x], after[y][x])) {
      flags[i] = 2;
    }
  }
  final regions = <List<int>>[];
  final queue = <int>[];
  void add(int i) {
    if (flags[i] == 2) {
      flags[i] = 0;
      queue.add(i);
    }
  }

  for (var pos = 0; pos < flags.length; pos++) {
    if (flags[pos] != 2) continue;
    int x0 = pos % w, x1 = x0, y0 = pos ~/ w, y1 = y0, count = 0;
    add(pos);
    while (queue.isNotEmpty) {
      final i = queue.removeLast(), x = i % w, y = i ~/ w;
      count++;
      x0 = min(x0, x);
      x1 = max(x1, x);
      y0 = min(y0, y);
      y1 = max(y1, y);
      if (x > 0) add(i - 1);
      if (x + 1 < w) add(i + 1);
      if (y > 0) add(i - w);
      if (y + 1 < h) add(i + w);
    }
    regions.add([x0, y0, x1 - x0 + 1, y1 - y0 + 1, count]);
  }
  regions.sort((a, b) {
    for (var i = 0; i < 5; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return 0;
  });
  final digest = _digestJson([profile, after, masks], compact: true),
      approval = data['approval'];
  final author = _fold(data['author'] as String),
      reviewer = _fold(approval?['reviewer'] ?? '');
  return {
    'candidate': digest,
    'regions': regions,
    'masked': masked,
    'comparison': _edges(before, sanitized),
    'reviewed':
        author.isNotEmpty &&
        reviewer.isNotEmpty &&
        author != reviewer &&
        approval?['digest'] == digest &&
        approval['accepted'] == true,
  };
}

_Map stagedDistribution(_Map data) {
  final now = _eventInstant(data['now']);
  final String build = data['build'], previous = data['previous'];
  final num limit = data['maxError'];
  _check(
    build.isNotEmpty &&
        previous.isNotEmpty &&
        build != previous &&
        limit > 0 &&
        limit <= 1,
  );
  final groups = <_Map>[], seen = <String>{};
  bool blocked = false;
  String? stopped;
  for (final group in data['groups']) {
    final String name = group['name'];
    _check(name.isNotEmpty && seen.add(name));
    final start = _eventInstant(group['start']),
        end = _eventInstant(group['expires']);
    _check(start.isBefore(end) && group['minimum'] >= 1 && group['hours'] >= 0);
    final sessions = <String, bool>{}, journeys = <String>{};
    for (final row in group['feedback']) {
      if (row['build'] != build || row['channel'] != group['channel']) continue;
      final at = _eventInstant(row['at']);
      if (at.isBefore(start) || at.isAfter(now) || !at.isBefore(end)) continue;
      _check(
        _present(row['session']) &&
            _present(row['journey']) &&
            row['error'] is bool,
      );
      sessions[row['session']] =
          sessions[row['session']] == true || row['error'];
      journeys.add(row['journey']);
    }
    final rate = sessions.isEmpty
        ? null
        : sessions.values.where((v) => v).length / sessions.length;
    final state = blocked
        ? 'blocked'
        : !now.isBefore(end)
        ? 'expired'
        : rate != null && rate >= limit
        ? 'stop'
        : sessions.length < group['minimum'] ||
              now.difference(start).inMicroseconds / 3600000000 < group['hours']
        ? 'wait'
        : 'eligible';
    if (state == 'stop') stopped = name;
    blocked = state != 'eligible';
    groups.add({
      'name': name,
      'state': state,
      'sessions': sessions.length,
      'errorRate': rate,
      'journeys': journeys.sorted(),
    });
  }
  final reader = data['reader'];
  final compatible =
      reader?['build'] == previous &&
      reader['schema'] == data['schema'] &&
      reader['opened'] == true;
  final extras = <String, dynamic>{};
  if (data.containsKey('platforms')) {
    final targets = _strings(data['platforms']);
    _check(
      targets.isNotEmpty &&
          targets.toSet().length == targets.length &&
          targets.every(_rolloutGuidance.containsKey),
    );
    extras['instructions'] = {
      for (final k in targets)
        k: {
          'build': build,
          'install': _rolloutGuidance[k],
          'rollback': previous,
        },
    };
  }
  if (data.containsKey('rehearsal')) {
    const order = ['pause', 'verify-reader', 'restore', 'smoke'];
    final done = <String>[];
    if (stopped != null) {
      for (final item in data['rehearsal']) {
        if (done.length >= (compatible ? 4 : 1) ||
            item['action'] != order[done.length] ||
            item['ok'] != true ||
            item['group'] != stopped ||
            item['build'] != previous)
          break;
        done.add(order[done.length]);
      }
    }
    extras['rehearsal'] = {
      'group': stopped,
      'completed': done,
      'pending': stopped == null ? [] : order.skip(done.length).toList(),
    };
  }
  return {
    ...extras,
    'build': build,
    'groups': groups,
    'rollback': previous,
    'readerConfirmed': compatible,
    'pending': compatible ? [] : ['check previous reader'],
    'release': null,
  };
}

const _rolloutGuidance = {
  "android": "Compare APK checksum and application ID. Install on a shared test device.",
  "ios": "Open TestFlight invitation for the assigned group and check build number.",
  "windows": "Check signature and checksum. Unpacking the portable package in a new test directory.",
  "macos":
      "Check the signed app and checksum. Start with a separate test profile.",
  "linux": "Check archives and unpack them into your own directory. Checking Libraries and Start Path.",
  "web": "Open shared test URL in a separate browser profile and compare build number.",
};
