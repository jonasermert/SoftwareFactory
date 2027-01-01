part of '../../factory_server.dart';

const _defaults = <String, dynamic>{
  'dependsOn': [],
  'priority': 'normal',
  'due': '',
  'description': '',
  'category': '',
  'labels': [],
  'agent': '',
  'checklist': [],
  'archived': false,
  'parent': null,
};
const _priorities = ['low', 'normal', 'high', 'critical'];
const _stale = Denied(409, 'stale');
void _require(bool ok) {
  if (!ok) throw const FormatException('Invalid board request');
}

bool _keys(Map data, Set<String> fields) =>
    data.length == fields.length && fields.every(data.containsKey);
bool _positive(dynamic id) => id is int && id > 0;
String _text(dynamic value, int limit, [bool required = false]) {
  if (value is! String ||
      value.runes.length > limit ||
      (required && value.trim().isEmpty))
    throw const FormatException('Invalid text');
  return value.trim();
}

bool _date(dynamic value) =>
    value is String &&
    RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(value) &&
    !value.startsWith('0000') &&
    DateTime.tryParse(value)?.toIso8601String().substring(0, 10) == value;
void _ids(dynamic ids) => _require(
  ids is List && ids.every(_positive) && ids.toSet().length == ids.length,
);

void _validate(RowData fields, Set<String> agents) {
  _ids(fields['dependsOn']);
  _require(
    _priorities.contains(fields['priority']) &&
        fields['archived'] is bool &&
        (fields['parent'] == null || fields['parent'] is int),
  );
  _require(fields['due'] == '' || _date(fields['due']));
  _require(
    _text(fields['agent'], 80).isEmpty || agents.contains(fields['agent']),
  );
  fields['description'] = _text(fields['description'], 6000);
  fields['category'] = _text(fields['category'], 50);
  final labels = fields['labels'], items = fields['checklist'];
  _require(
    labels is List &&
        labels.length <= 12 &&
        items is List &&
        items.length <= 40,
  );
  fields['labels'] = [for (final item in labels) _text(item, 32, true)]
      .toSet()
      .toList();
  for (final item in items) {
    _require(
      item is RowData && _keys(item, {'title', 'done'}) && item['done'] is bool,
    );
    item['title'] = _text(item['title'], 140, true);
  }
}

void resolveDependencies(Map<int, RowData> tasks) {
  final waiting = <int, int>{};
  final ready = <int>[];
  for (final entry in tasks.entries) {
    final ids = entry.value['dependsOn'] ??= [];
    _ids(ids);
    entry.value['successors'] = <int>[];
    waiting[entry.key] = ids.length;
    if (ids.isEmpty) ready.add(entry.key);
  }
  for (final entry in tasks.entries) {
    for (final before in entry.value['dependsOn']) {
      _require(
        before != entry.key &&
            tasks.containsKey(before) &&
            tasks[before]!['project'] == entry.value['project'],
      );
      tasks[before]!['successors'].add(entry.key);
    }
  }
  while (ready.isNotEmpty) {
    final row = tasks[ready.removeLast()]!;
    final blockers = [
      for (final id in row['dependsOn'])
        if (tasks[id]!['state'] != 'done' || tasks[id]!['blocked']) id,
    ];
    row['blockers'] = blockers;
    row['blocked'] = blockers.isNotEmpty;
    row['archiveLocked'] =
        row['successors'].isNotEmpty && row['state'] != 'done';
    _require(!(row['archived'] == true && row['archiveLocked']));
    for (final after in row['successors']) {
      if (waiting.update(after, (v) => v - 1) == 0) ready.add(after);
    }
  }
  _require(waiting.values.every((v) => v == 0));
}

class TaskBoard {
  TaskBoard(this.db, this.projects, this.agents);
  final BoardStore db;
  final Map<String, RowData> projects;
  final Set<String> agents;
  final unavailable = <String>{};

  Future<Map<int, RowData>> graph() async {
    final tasks = <int, RowData>{};
    for (final row in await db.rows('SELECT * FROM tasks ORDER BY id DESC')) {
      final fields = jsonDecode(row['details']);
      tasks[row['id']] = {..._defaults, ...fields, ...row, 'events': []}
        ..remove('details')
        ..remove('issue')
        ..remove('order');
    }
    resolveDependencies(tasks);
    return tasks;
  }

  Future<RowData> read(RowData user) async {
    final tasks = await graph();
    for (final row in await db.rows(
      'SELECT * FROM task_events ORDER BY id DESC',
    )) {
      tasks[row['task']]!['events'].add(row);
    }
    for (final row in await db.rows(
      'SELECT * FROM work_orders ORDER BY version',
    )) {
      final doc = jsonDecode(row['document']);
      tasks[row['task']]!['order'] = {
        'version': row['version'],
        'sha256': doc['sha256'],
        'taskRevision': doc['taskRevision'],
      };
    }
    for (final row in await db.rows('SELECT * FROM issue_links')) {
      final age = DateTime.now().difference(DateTime.parse(row['fetched']));
      tasks[row['task']]!['issue'] = {
        'repositoryId': row['repository_id'],
        'number': row['number'],
        'repository': row['repository'],
        'fetchedAt': row['fetched'],
        'stale':
            unavailable.contains(tasks[row['task']]!['project']) ||
            age.isNegative ||
            age.inSeconds >= 60,
      };
    }
    final plans = await _plans(db, tasks);
    bool visible(RowData row) =>
        user['role'] == 'admin' ||
        (projects.containsKey(row['project']) &&
            user['projects'].contains(row['project']));
    return {
      'tasks': tasks.values.where(visible).toList(),
      'milestones': plans.values.where(visible).toList(),
      'views': await _personal(db, projects, user),
    };
  }

  /// Called with the active identity and the mutation inside one write transaction.
  Future<int?> change(RowData data, RowData user, {_Source? source}) async {
    if (_viewActions.contains(data['action'])) {
      await _changeView(db, projects, user, data);
      return null;
    }
    void authorize(String key) {
      final role = user['role'];
      if (role == 'viewer' ||
          role != 'admin' &&
              (!projects.containsKey(key) || !user['projects'].contains(key)) ||
          role == 'developer' &&
              (data.containsKey('archived') ||
                  (data['patch'] is Map &&
                      data['patch'].containsKey('archived')))) {
        throw const Denied();
      }
    }

    if (['saveMilestone', 'closeMilestone'].contains(data['action'])) {
      _require(projects.containsKey(data['project']));
      authorize(data['project']);
      final key = await _planChange(db, data, await graph());
      await db.audit(user['name'], "task.${data['action']}", '$key');
      return key;
    }
    final int id;
    String kind, note;
    List previous = [];
    bool moved = false;
    if (!data.containsKey('id')) {
      final project = data['project'];
      _require(
        project is String &&
            projects.containsKey(project) &&
            data.keys.every({..._defaults.keys, 'project', 'title'}.contains),
      );
      authorize(project);
      final title = _text(data['title'], 140, true);
      final fields = {..._defaults, ...data}
        ..remove('title')
        ..remove('project');
      _validate(fields, agents);
      if (fields['parent'] != null) {
        final parent = (await db.rows('SELECT * FROM tasks WHERE id=?', [
          fields['parent'],
        ])).firstOrNull;
        _require(parent != null && parent['project'] == project);
        final meta = jsonDecode(parent!['details']);
        _require(meta['archived'] != true && meta['parent'] == null);
      }
      await db.customStatement(
        'INSERT INTO tasks(project,title,details) VALUES(?,?,?)',
        [project, title, jsonEncode(fields)],
      );
      id = (await db.rows('SELECT last_insert_rowid() AS id')).single['id'];
      kind = 'created';
      note = 'Task created';
      if (source != null) {
        await db.customStatement(
          'INSERT INTO issue_links(task,repository_id,number,repository,fetched) VALUES (?,?,?,?,?)',
          [id, source.id, source.number, source.repo, source.fetched],
        );
        note = 'From GitHub Issue #${source.number} created';
      }
    } else {
      _require(data['id'] is int);
      id = data['id'];
      final row =
          (await db.rows('SELECT * FROM tasks WHERE id=?', [id])).firstOrNull ??
          (throw _stale);
      authorize(row['project']);
      final fields = <String, dynamic>{
        ..._defaults,
        ...jsonDecode(row['details']),
      };
      final RowData patch;
      if (_keys(data, {'id', 'from', 'state'})) {
        if (data['from'] != row['state']) throw _stale;
        patch = {'state': data['state']};
      } else {
        _require(
          data['revision'] is int &&
              (_keys(data, {'id', 'revision', 'patch'}) ||
                  _keys(data, {'id', 'revision', 'comment'})),
        );
        if (data['revision'] != row['revision']) throw _stale;
        _require(
          data.containsKey('comment') ||
              data['patch'] is RowData && data['patch'].isNotEmpty,
        );
        patch = data['patch'] ?? {};
      }
      _require(
        fields['archived'] != true ||
            (patch.length == 1 && patch['archived'] == false),
      );
      _require(
        !patch.containsKey('parent') &&
            patch.keys.every({..._defaults.keys, 'title', 'state'}.contains),
      );
      final title = _text(
        patch.containsKey('title') ? patch['title'] : row['title'],
        140,
        true,
      );
      final state = patch.containsKey('state') ? patch['state'] : row['state'];
      _require(['todo', 'doing', 'done'].contains(state));
      moved = state != row['state'];
      previous = fields['dependsOn'];
      fields.addEntries(
        patch.entries.where((e) => _defaults.containsKey(e.key)),
      );
      _validate(fields, agents);
      kind = 'edited';
      note = (patch.keys.toList()..sort()).join(', ');
      if (data.containsKey('comment')) {
        kind = 'comment';
        note = _text(data['comment'], 2000, true);
      } else if (patch.containsKey('archived')) {
        kind = fields['archived'] ? 'archived' : 'restored';
        note = fields['archived'] ? 'Archived' : 'Restoration';
      } else if (moved) {
        kind = 'moved';
        note = "${row['state']} → $state";
      }
      if (!const ListEquality().equals(previous, fields['dependsOn'])) {
        final ids = fields['dependsOn'] as List;
        note +=
            ' · Conditions ' +
            (ids.isEmpty ? 'removed' : ids.map((n) => '#$n').join(', '));
      }
      await db.customStatement(
        'UPDATE tasks SET title=?,state=?,details=?,revision=revision+1 WHERE id=?',
        [title, state, jsonEncode(fields), id],
      );
    }
    final cards = await graph(), current = cards[id]!;
    for (final before in current['dependsOn']) {
      _require(previous.contains(before) || !cards[before]!['archived']);
    }
    _require(!moved || current['state'] == 'todo' || !current['blocked']);
    await db.customStatement(
      'INSERT INTO task_events(task,kind,message) VALUES (?,?,?)',
      [id, kind, note],
    );
    await db.audit(
      user['name'],
      source == null ? 'task.$kind' : 'task.issue',
      '$id',
    );
    return id;
  }
}
