part of '../../factory_server.dart';

const _viewActions = {'saveView', 'deleteView', 'defaultView', 'openView'};
Future<String?> _reason(
  BoardStore db,
  Map<String, RowData> projects,
  RowData user,
  RowData filters,
) async {
  bool allowed(String key) =>
      projects.containsKey(key) &&
      projects[key]!['available'] != false &&
      (user['role'] == 'admin' || user['projects'].contains(key));
  final project = filters['project'];
  if (project != '' && !allowed(project)) return 'project';
  final id = int.tryParse(filters['milestone']);
  if (id != null) {
    final plan = (await db.rows(
      'SELECT project,closed FROM milestones WHERE id=?',
      [id],
    )).firstOrNull;
    if (plan == null) return 'missing';
    if (!allowed(plan['project']) ||
        project != '' && project != plan['project'])
      return 'project';
    if (plan['closed'] == 1) return 'closed';
  }
  return null;
}

Future<List<RowData>> _personal(
  BoardStore db,
  Map<String, RowData> projects,
  RowData user,
) async {
  final result = <RowData>[];
  for (final row in await db.rows(
    'SELECT id,name,filters,revision,startup FROM board_views WHERE owner=? ORDER BY name',
    [user['name']],
  )) {
    final filters = jsonDecode(row['filters']);
    final reason = await _reason(db, projects, user, filters);
    result.add({
      ...row,
      'startup': row['startup'] == 1,
      'reason': reason,
      'filters': reason == null ? filters : null,
    });
  }
  return result;
}

Future<void> _changeView(
  BoardStore db,
  Map<String, RowData> projects,
  RowData user,
  RowData data,
) async {
  final owner = user['name'], id = data['view'], action = data['action'];
  if (action == 'openView') {
    _require(_keys(data, {'action', 'view'}) && id is int);
    if ((await db.rows('SELECT 1 FROM board_views WHERE owner=? AND id=?', [
      owner,
      id,
    ])).isEmpty)
      throw _stale;
    return;
  }
  _require(
    _keys(data, {
      'action',
      'view',
      'revision',
      if (action == 'saveView') ...['name', 'filters'],
    }),
  );
  if (id != null) {
    _require(id is int && data['revision'] is int);
    if ((await db.rows(
      'SELECT 1 FROM board_views WHERE owner=? AND id=? AND revision=?',
      [owner, id, data['revision']],
    )).isEmpty)
      throw _stale;
  } else {
    _require(data['revision'] == null && action != 'deleteView');
  }
  if (action == 'deleteView') {
    await db.customStatement('DELETE FROM board_views WHERE owner=? AND id=?', [
      owner,
      id,
    ]);
  } else if (action == 'defaultView') {
    await db.customStatement(
      'UPDATE board_views SET startup=0,revision=revision+1 WHERE owner=? AND startup=1',
      [owner],
    );
    if (id != null)
      await db.customStatement(
        'UPDATE board_views SET startup=1,revision=revision+1 WHERE owner=? AND id=?',
        [owner, id],
      );
  } else {
    final filters = data['filters'], name = data['name'];
    _validateView(name, filters);
    _require(await _reason(db, projects, user, filters) == null);
    if ((await db.rows(
      'SELECT 1 FROM board_views WHERE owner=? AND name=? AND id!=?',
      [owner, name.trim(), id ?? -1],
    )).isNotEmpty)
      throw _stale;
    if (id == null) {
      await db.customStatement(
        'INSERT INTO board_views(owner,name,filters,revision,startup) VALUES(?,?,?,1,0)',
        [owner, name.trim(), _canonical(filters)],
      );
    } else {
      await db.customStatement(
        'UPDATE board_views SET name=?,filters=?,revision=revision+1 WHERE owner=? AND id=?',
        [name.trim(), _canonical(filters), owner, id],
      );
    }
  }
}

void _validateView(dynamic name, dynamic filters) {
  bool printable(dynamic s) =>
      s is String && !RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true).hasMatch(s);
  _require(
    printable(name) && name.trim().isNotEmpty && name.trim().runes.length <= 60,
  );
  const flags = {'overdue', 'blocked', 'archive'};
  const text = {'project', 'priority', 'milestone', 'agent', 'search', 'sort'};
  _require(filters is RowData && _keys(filters, {...flags, ...text}));
  _require(
    flags.every((k) => filters[k] is bool) &&
        text.every(
          (k) => printable(filters[k]) && filters[k].runes.length <= 200,
        ),
  );
  _require(
    ['', ..._priorities].contains(filters['priority']) &&
        ['newest', 'oldest', 'due', 'priority'].contains(filters['sort']) &&
        RegExp(r'^(?:backlog|[1-9][0-9]{0,17})?$')
            .hasMatch(filters['milestone']) &&
        RegExp(r'^(?:[a-z0-9][a-z0-9-]*)?$').hasMatch(filters['project']),
  );
}
