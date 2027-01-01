part of '../../factory_reports.dart';

/// Match a GitHub CLI export against the installed lab and acceptance packs.
_Map phaseQueue(List<dynamic> issues) {
  final entries = phaseOverview('', null, 0, {})['entries'] as List;
  final catalog = {
    for (final row in entries.cast<_Map>()) row['phase'] as int: row,
  };
  final seen = <int>{}, tasks = <_Map>[], gaps = <_Map>[];
  final pattern = RegExp(r'^Phase ([1-9][0-9]*) · (.+)$');
  for (final _Map row in issues) {
    final id = row['number'];
    if (id is! int ||
        id < 1 ||
        !seen.add(id) ||
        !['OPEN', 'CLOSED'].contains(row['state']))
      throw const FormatException('Check issue number or state');
    if (row['state'] == 'CLOSED') continue;
    final match = pattern.firstMatch(row['title']);
    if (match == null) {
      gaps.add({'issue': id, 'reason': 'Title without a clear phase'});
      continue;
    }
    final phase = int.parse(match[1]!);
    final entry = catalog[phase];
    if (entry == null || entry['issue'] != id) {
      gaps.add({
        'issue': id,
        'phase': phase,
        'reason': 'Phase and issue disagree',
      });
      continue;
    }
    tasks.add({
      'phase': phase,
      'issue': id,
      'section': entry['section'],
    });
  }
  tasks.sort((a, b) => (a['phase'] as int).compareTo(b['phase']));
  return {
    'matched': tasks.length,
    'unresolved': gaps,
    'sections': _counts(tasks.map((t) => t['section'] as String)),
    'tasks': tasks,
    'release': null,
  };
}

int _amount(dynamic n) {
  if (n is! int || n < 0)
    throw const FormatException('Expected a nonnegative integer');
  return n;
}

int _total(int a, int b) => _amount(a + b);

typedef _Lane = ({int free, String? previous});
typedef _Candidate = ({
  int start,
  bool running,
  int due,
  String id,
  int lane,
  String? parent,
});

int _earlier(_Candidate a, _Candidate b) {
  if (a.start != b.start) return a.start.compareTo(b.start);
  if (a.running != b.running) return a.running ? -1 : 1;
  if (a.due != b.due) return a.due.compareTo(b.due);
  return a.id.compareTo(b.id);
}

_Map _schedulePortfolio(
  Map<String, _Map> tasks,
  _Map capacity, [
  String? extra,
]) {
  final lanes = {
    for (final e in capacity.entries)
      e.key: <_Lane>[
        for (final slot in e.value as List)
          (free: _amount(slot), previous: null),
      ],
  };
  if (extra != null) (lanes[extra] ??= []).add((free: 0, previous: null));
  final pending = Map.of(tasks),
      ends = <String, int>{},
      chains = <String, List<String>>{},
      rows = <_Map>[];
  String? last;
  while (pending.isNotEmpty) {
    _Candidate? next;
    for (final e in pending.entries) {
      final task = e.value;
      final deps = (task['after'] as List).cast<String>();
      if (!deps.every(ends.containsKey)) continue;
      final pool = lanes[task['platform']];
      if (pool == null || pool.isEmpty)
        throw const FormatException('no runner available');
      int index = 0;
      for (var i = 1; i < pool.length; i++) {
        if (pool[i].free < pool[index].free) index = i;
      }
      final lane = pool[index];
      String? dependency;
      for (final key in deps) {
        if (dependency == null || ends[key]! > ends[dependency]!)
          dependency = key;
      }
      final ready = ends[dependency] ?? 0;
      final _Candidate choice = (
        start: max(ready, lane.free),
        running: task['state'] == 'running',
        due: _amount(task['due']),
        id: e.key,
        lane: index,
        parent: lane.free > ready ? lane.previous : dependency,
      );
      if (next == null || _earlier(choice, next) < 0) next = choice;
    }
    if (next == null)
      throw const FormatException('cycle or unavailable prerequisite');
    final task = pending.remove(next.id)!;
    final end = _total(
      _total(next.start, _amount(task['duration'])),
      _amount(task['buffer']),
    );
    lanes[task['platform']]![next.lane] = (free: end, previous: next.id);
    chains[next.id] = [...?chains[next.parent], next.id];
    ends[next.id] = end;
    if (last == null || end > ends[last]!) last = next.id;
    rows.add({
      'id': next.id,
      'project': task['project'],
      'start': next.start,
      'end': end,
      'slack': next.due - end,
      'platform': task['platform'],
    });
  }
  return {
    'finish': ends[last] ?? 0,
    'critical': chains[last] ?? <String>[],
    'rows': rows,
  };
}

/// Local trusted snapshot only. A preview role is not an authorization check.
_Map portfolioPlan(_Map snapshot, String role, String extra) {
  final allowed = Set<String>.from(snapshot['roles'][role] ?? []);
  final _Map projects = snapshot['projects'];
  final visible = <String, _Map>{}, tasks = <String, _Map>{};
  for (final e in projects.entries) {
    if (!allowed.contains(e.key)) continue;
    const keys = ['group', 'owner', 'backup', 'reviews'];
    if (!keys.every((e.value as _Map).containsKey))
      throw const FormatException('project');
    visible[e.key] = {
      for (final k in keys) k: e.value[k],
      'cost_cents': 0,
      'active': 0,
      'load_minutes': 0,
    };
  }
  for (final _Map item in snapshot['queue']) {
    final project = visible[item['project']];
    if (project == null || !['queued', 'running'].contains(item['state']))
      continue;
    final id = item['id'];
    if (id is! String || id.isEmpty || tasks.containsKey(id))
      throw const FormatException('invalid or duplicate task');
    tasks[id] = item;
    project['active']++;
    project['load_minutes'] = _total(
      project['load_minutes'],
      _total(_amount(item['duration']), _amount(item['buffer'])),
    );
  }
  var cost = 0;
  for (final _Map build in snapshot['builds']) {
    final names = Set<String>.from(build['projects']).sorted();
    if (names.isEmpty || !names.every(projects.containsKey))
      throw const FormatException('invalid allocation');
    final cents = _amount(build['cents']);
    for (final (i, name) in names.indexed) {
      if (!visible.containsKey(name)) continue;
      final share = cents ~/ names.length + (i < cents % names.length ? 1 : 0);
      cost = _total(cost, share);
      visible[name]!['cost_cents'] += share;
    }
  }
  final current = _schedulePortfolio(tasks, snapshot['capacity']);
  final scenario = _schedulePortfolio(tasks, snapshot['capacity'], extra);
  return {
    'projects': visible,
    'active': tasks.length,
    'current': current,
    'scenario': scenario,
    'saved_minutes': current['finish'] - scenario['finish'],
    'cost_cents': cost,
  };
}
