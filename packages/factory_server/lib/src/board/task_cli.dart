part of '../../factory_server.dart';

/// Local operator commands require direct filesystem access to the profile.
/// The loopback server and desktop protocol never dispatch these commands.
class TaskCommands {
  TaskCommands(this.board);
  final TaskBoard board;
  static const _operator = <String, dynamic>{
    'role': 'admin',
    'name': '@local',
    'projects': [],
  };

  ArgParser _parser(String action) {
    final parser = ArgParser();
    void option(String name) => parser.addOption(name);
    void flag(String name) => parser.addFlag(name, negatable: false);
    void many(String name) => parser.addMultiOption(name, splitCommas: false);
    if (action == 'plan') {
      many('card');
      option('edit');
      option('token');
    }
    if (['preview', 'close'].contains(action)) option('target');
    if (action == 'close') parser.addOption('confirm', mandatory: true);
    if (action == 'list') {
      parser.addOption('project', allowed: board.projects.keys);
      for (final name in ['archived', 'backlog', 'blocked', 'overdue'])
        flag(name);
      option('milestone');
      option('search');
    }
    if (['edit', 'comment', 'archive', 'restore', 'check'].contains(action))
      option('revision');
    if (['edit', 'list'].contains(action))
      parser.addOption('state', allowed: ['todo', 'doing', 'done']);
    if (['add', 'edit', 'list'].contains(action)) {
      parser.addOption('priority', allowed: _priorities);
      option('agent');
      option('category');
      many('label');
    }
    if (['add', 'edit'].contains(action)) {
      many('depends-on');
      option('due');
      option('description');
      many('item');
    }
    if (action == 'add') option('parent');
    if (action == 'edit') {
      option('title');
      flag('clear-labels');
      flag('clear-dependencies');
    }
    if (action == 'check') flag('undo');
    return parser;
  }

  Future<int> run(
    List<String> args,
    void Function(Object) output,
    void Function(String) error,
  ) async {
    try {
      const counts = {
        'milestones': 1,
        'plan': 4,
        'preview': 1,
        'close': 1,
        'list': 0,
        'add': 2,
        'edit': 1,
        'show': 1,
        'comment': 2,
        'check': 2,
        'archive': 1,
        'restore': 1,
      };
      if (args.isEmpty || !counts.containsKey(args.first))
        throw const FormatException('Unknown task command');
      final action = args.first;
      final options = _parser(action).parse(args.skip(1));
      final rest = options.rest;
      if (rest.length != counts[action] ||
          ['add', 'plan', 'milestones'].contains(action) &&
              !board.projects.containsKey(rest.first) ||
          action == 'list' &&
              options.flag('backlog') &&
              options.wasParsed('milestone') ||
          action == 'edit' &&
              options.flag('clear-dependencies') &&
              options.wasParsed('depends-on')) {
        throw const FormatException('Invalid task arguments');
      }
      final values = <String, dynamic>{
        for (final name in options.options) name: options[name],
      };
      for (final name in [
        'milestone',
        'revision',
        'target',
        'edit',
        'parent',
      ]) {
        if (values[name] != null)
          values[name] = int.parse(values[name], radix: 10);
      }
      for (final name in ['card', 'depends-on']) {
        if (values[name] != null)
          values[name] = (values[name] as List<String>)
              .map((v) => int.parse(v, radix: 10))
              .toList();
      }
      if (!['list', 'add', 'plan', 'milestones'].contains(action))
        values['id'] = int.parse(rest.first, radix: 10);
      if (action == 'check') values['number'] = int.parse(rest.last, radix: 10);
      try {
        Future<Object> execute() => _execute(action, values, rest);
        final readonly = [
          'list',
          'show',
          'milestones',
          'preview',
        ].contains(action);
        output(
          await (readonly
              ? board.db.transaction(execute)
              : board.db.write(execute)),
        );
        return 0;
      } on Denied catch (e) {
        error(
          e.status == 409
              ? 'Version conflict. Reading the card again.'
              : e.reason,
        );
        return 1;
      } on FormatException catch (e) {
        error(e.message);
        return 1;
      } on sql.SqliteException {
        error('Board unavailable');
        return 1;
      }
    } on FormatException catch (e) {
      error(e.message);
      return 2;
    }
  }

  Future<Object> _execute(
    String action,
    RowData args,
    List<String> rest,
  ) async {
    final snapshot = await board.read(_operator);
    Map<int, RowData> index(String name) => {
      for (final row in snapshot[name]) row['id'] as int: row as RowData,
    };
    final tasks = index('tasks'), plans = index('milestones');
    Future<RowData> updated(RowData data, {bool plan = false}) async {
      final id = await board.change(data, _operator);
      final result = await board.read(_operator);
      return (result[plan ? 'milestones' : 'tasks'] as List).singleWhere(
        (r) => r['id'] == id,
      );
    }

    final id = args['id'];
    switch (action) {
      case 'milestones':
        return plans.values.where((p) => p['project'] == rest.single).toList();
      case 'plan':
        final cards = args['card'] as List<int>;
        if (!cards.every(tasks.containsKey))
          throw const FormatException('Unknown task');
        return updated({
          'action': 'saveMilestone',
          'project': rest.first,
          'milestone': args['edit'],
          'token': args['token'],
          'goal': rest[1],
          'start': rest[2],
          'end': rest[3],
          'cards': [
            for (final n in cards) {'id': n, 'revision': tasks[n]!['revision']},
          ],
        }, plan: true);
      case 'preview':
      case 'close':
        final plan = plans[id];
        if (plan == null) throw const FormatException('Unknown milestone');
        if (plan['closed']) return plan;
        final target = plans[args['target']];
        if (args['target'] != null &&
            (target == null ||
                target['closed'] ||
                target['project'] != plan['project'] ||
                target['start'].compareTo(plan['end']) <= 0)) {
          throw const FormatException(
            'The goal must be a later open milestone in the same project',
          );
        }
        final data = {
          'action': 'closeMilestone',
          'project': plan['project'],
          'milestone': id,
          'token': plan['token'],
          'target': args['target'],
          'targetToken': target?['token'],
          'confirm': true,
        };
        final proof = _digest(_canonical(data));
        if (action == 'preview') {
          return {
            'goal': plan['goal'],
            'target': target?['goal'] ?? 'Backlog',
            'confirm': proof,
            'cards': [
              for (final n in plan['pending'])
                {
                  'id': n,
                  'title': tasks[n]!['title'],
                  'blocked': tasks[n]!['blocked'],
                },
            ],
          };
        }
        if (args['confirm'] != proof) throw _stale;
        return updated(data, plan: true);
      case 'list':
        final today = DateTime.now().toIso8601String().substring(0, 10);
        return tasks.values.where((row) {
          if (args['backlog'] && row['milestone'] != null ||
              args['blocked'] && !row['blocked'] ||
              args['archived'] != row['archived'])
            return false;
          for (final key in [
            'project',
            'state',
            'priority',
            'agent',
            'category',
            'milestone',
          ]) {
            if (args[key] != null && args[key] != row[key]) return false;
          }
          if (!(args['label'] as List).every(row['labels'].contains))
            return false;
          if (args['overdue'] &&
              (row['due'] == '' ||
                  row['due'].compareTo(today) >= 0 ||
                  row['state'] == 'done' ||
                  row['archived']))
            return false;
          String fold(String value) =>
              value.toLowerCase().replaceAll('ß', 'ss').replaceAll('ς', 'σ');
          return fold(
            [row['title'], row['description'], ...row['labels']].join(' '),
          ).contains(fold(args['search'] ?? ''));
        }).toList();
    }

    final row = tasks[id];
    if (action != 'add') {
      if (row == null) throw const FormatException('Unknown task');
      if (action == 'show') return row;
      if (args['revision'] != null && args['revision'] != row['revision'])
        throw _stale;
    }
    final patch = <String, dynamic>{};
    final data = <String, dynamic>{'id': id, 'revision': row?['revision']};
    switch (action) {
      case 'add':
      case 'edit':
        for (final key in [
          'title',
          'parent',
          'due',
          'priority',
          'category',
          'state',
          'agent',
          'description',
        ]) {
          if (args[key] != null) patch[key] = args[key];
        }
        if (args['label'].isNotEmpty || args['clear-labels'] == true)
          patch['labels'] = args['label'];
        if (args['depends-on'].isNotEmpty || args['clear-dependencies'] == true)
          patch['dependsOn'] = args['depends-on'];
        if (args['item'].isNotEmpty)
          patch['checklist'] = [
            ...?row?['checklist'],
            for (final title in args['item']) {'title': title, 'done': false},
          ];
        if (action == 'add')
          return updated({...patch, 'project': rest.first, 'title': rest.last});
      case 'check':
        final items = row!['checklist'] as List;
        final number = args['number'] as int;
        if (number < 1 || number > items.length)
          throw const FormatException('Checkpoint does not exist');
        items[number - 1]['done'] = !args['undo'];
        patch['checklist'] = items;
      case 'comment':
        return updated({...data, 'comment': rest.last});
      case 'archive':
      case 'restore':
        patch['archived'] = action == 'archive';
    }
    return updated({...data, 'patch': patch});
  }
}
