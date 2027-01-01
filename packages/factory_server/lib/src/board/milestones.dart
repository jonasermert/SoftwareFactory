part of '../../factory_server.dart';

// The v1 revision token uses sorted keys, ASCII escapes and spaced separators.
String _canonical(dynamic value, {bool compact = false}) {
  final comma = compact ? ',' : ', ', colon = compact ? ':' : ': ';
  String encode(dynamic item) => _canonical(item, compact: compact);
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return '{' +
        keys.map((k) => encode(k) + colon + encode(value[k])).join(comma) +
        '}';
  }
  if (value is List) return '[' + value.map(encode).join(comma) + ']';
  return jsonEncode(value).replaceAllMapped(
    RegExp(r'[^\x00-\x7e]'),
    (m) => r'\u' + m[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0'),
  );
}

void _period(RowData row) {
  _require(
    row['goal'] is String &&
        row['goal'].trim().isNotEmpty &&
        row['goal'].trim().runes.length <= 140 &&
        _date(row['start']) &&
        _date(row['end']) &&
        row['start'].compareTo(row['end']) <= 0,
  );
}

Future<Map<int, RowData>> _plans(BoardStore db, Map<int, RowData> tasks) async {
  final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
  final plans = <int, RowData>{};
  for (final row in await db.rows(
    'SELECT * FROM milestones ORDER BY closed,start,id',
  )) {
    _require(
      _positive(row['id']) &&
          _positive(row['revision']) &&
          [0, 1].contains(row['closed']),
    );
    _period(row);
    plans[row['id']] = {
      ...row,
      'closed': row['closed'] == 1,
      'cards': [],
      'pending': [],
      'total': 0,
      'done': 0,
      'blocked': 0,
      'overdue': 0,
      'archived': 0,
    };
  }
  for (final task in tasks.values) {
    task['milestone'] = null;
  }
  for (final link in await db.rows(
    'SELECT * FROM milestone_tasks ORDER BY task',
  )) {
    final task = tasks[link['task']]!, plan = plans[link['milestone']]!;
    _require(task['project'] == plan['project'] && task['milestone'] == null);
    task['milestone'] = plan['id'];
    plan['cards'].add(task['id']);
    if (task['archived']) {
      plan['archived']++;
      continue;
    }
    plan['total']++;
    if (task['blocked']) plan['blocked']++;
    if (task['state'] == 'done') {
      plan['done']++;
    } else {
      plan['pending'].add(task['id']);
      if (task['due'] != '' && task['due'].compareTo(today) < 0)
        plan['overdue']++;
    }
  }
  for (final plan in plans.values) {
    final versions = [
      for (final n in plan['cards'])
        [
          n,
          tasks[n]!['revision'],
          List<int>.from(tasks[n]!['blockers'])..sort(),
        ],
    ];
    plan['token'] = _digest(_canonical([plan, versions]));
  }
  return plans;
}

Future<int> _planChange(
  BoardStore db,
  RowData data,
  Map<int, RowData> tasks,
) async {
  final plans = await _plans(db, tasks), project = data['project'];
  var id = data['milestone'];
  final plan = plans[id];
  final close = data['action'] == 'closeMilestone';
  if (id != null) {
    _require(_positive(id) && plan != null && plan['project'] == project);
    if (plan!['closed']) {
      if (close && data['confirm'] == true) return id;
      throw _stale;
    }
    if (data['token'] != plan['token']) throw _stale;
  }
  Future<void> assign(int task, int? target) async {
    if (target == null) {
      await db.customStatement('DELETE FROM milestone_tasks WHERE task=?', [
        task,
      ]);
    } else {
      await db.customStatement(
        'INSERT INTO milestone_tasks VALUES (?,?) ON CONFLICT(task) DO UPDATE SET milestone=excluded.milestone',
        [task, target],
      );
    }
    await db.customStatement(
      'UPDATE tasks SET revision=revision+1 WHERE id=?',
      [task],
    );
    await db.customStatement(
      "INSERT INTO task_events(task,kind,message) VALUES (?,'milestone',?)",
      [task, target == null ? 'Back to the backlog' : 'Milestone #$target'],
    );
  }

  if (close) {
    _require(
      plan != null &&
          _keys(data, {
            'action',
            'project',
            'milestone',
            'token',
            'confirm',
            'target',
            'targetToken',
          }) &&
          data['confirm'] == true,
    );
    final target = data['target'], dest = plans[target];
    if (target != null) {
      _require(
        _positive(target) &&
            dest != null &&
            dest['project'] == project &&
            dest['start'].compareTo(plan!['end']) > 0 &&
            !dest['closed'],
      );
      if (data['targetToken'] != dest!['token']) throw _stale;
    } else {
      _require(data['targetToken'] == null);
    }
    for (final n in plan!['pending']) {
      await assign(n, target);
    }
    if (target != null && plan['pending'].isNotEmpty)
      await db.customStatement(
        'UPDATE milestones SET revision=revision+1 WHERE id=?',
        [target],
      );
    await db.customStatement(
      'UPDATE milestones SET closed=1,revision=revision+1 WHERE id=?',
      [id],
    );
  } else {
    _require(
      _keys(data, {
            'action',
            'project',
            'milestone',
            'token',
            'goal',
            'start',
            'end',
            'cards',
          }) &&
          data['cards'] is List,
    );
    _period(data);
    final selected = <int>{};
    for (final item in data['cards']) {
      _require(
        item is RowData &&
            _keys(item, {'id', 'revision'}) &&
            _positive(item['id']) &&
            _positive(item['revision']) &&
            selected.add(item['id']),
      );
      final task = tasks[item['id']];
      _require(task != null && task['project'] == project);
      if (task!['revision'] != item['revision'] ||
          ![null, id].contains(task['milestone']) ||
          task['archived'])
        throw _stale;
    }
    final old = <int>{
      if (plan != null)
        for (final n in plan['cards'])
          if (!tasks[n]!['archived']) n,
    };
    final period = [data['goal'].trim(), data['start'], data['end']];
    if (plan == null) {
      _require(data['token'] == null);
      await db.customStatement(
        'INSERT INTO milestones(project,goal,start,end,revision,closed) VALUES (?,?,?,?,1,0)',
        [project, ...period],
      );
      id = (await db.rows('SELECT last_insert_rowid() AS id')).single['id'];
    } else {
      await db.customStatement(
        'UPDATE milestones SET goal=?,start=?,end=?,revision=revision+1 WHERE id=?',
        [...period, id],
      );
    }
    for (final task
        in old.union(selected).difference(old.intersection(selected))) {
      await assign(task, selected.contains(task) ? id : null);
    }
  }
  return id;
}
