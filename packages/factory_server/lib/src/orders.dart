part of '../factory_server.dart';

String _orderHash(dynamic data) => orderHash(data);

List<RowData> _changes(RowData? before, RowData after) {
  if (before == null) return [];
  const labels = {
    ...orderLabels,
    'title': 'Title of the Card',
    'taskRevision': 'Card revision',
    'commit': 'Commit',
    'repository': 'Repository',
  };
  return [
    for (final key in labels.keys)
      if (before[key] != after[key])
        {
          'label': labels[key],
          'before': before[key].toString(),
          'after': after[key].toString(),
        },
  ];
}

RowData readOrderFile(
  Directory root,
  Directory state,
  String path, {
  required bool plan,
  required bool board,
  bool? dartFactory,
}) {
  final projects = parseProjectRegistry(
    File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
  );
  final handle = File(path).openSync();
  late final RowData doc;
  try {
    final bytes = handle.readSync(524289);
    _require(bytes.length <= 524288);
    doc = verifyOrder(jsonDecode(utf8.decode(bytes)), projects);
  } finally {
    handle.closeSync();
  }
  if (board) {
    final db = sql.sqlite3.open(
      p.join(state.path, 'board.sqlite3'),
      mode: sql.OpenMode.readOnly,
    );
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      final rows = db.select(
        'SELECT document FROM work_orders WHERE task=? AND version=?',
        [doc['taskId'], doc['version']],
      );
      _require(
        rows.length == 1 &&
            const DeepCollectionEquality().equals(
              verifyOrder(jsonDecode(rows.single['document'] as String)),
              doc,
            ),
      );
    } finally {
      db.close();
    }
  }
  if (dartFactory == true)
    _require(plan && projects[doc['project']]!['type'] == 'warp-factory');
  if (!plan) return doc;
  final blueprint = loadYaml(
    File(p.join(root.path, 'factory', 'factory.yaml')).readAsStringSync(),
  )['blueprint'];
  return simulateOrder(
    doc,
    projects[doc['project']]!,
    blueprint,
    dartFactory: dartFactory,
  );
}

Future<String> _inspectGit(
  Directory dir,
  List<String> args, {
  bool optional = false,
  Duration timeout = const Duration(seconds: 5),
}) async {
  final child = await Process.start(
    Platform.isWindows ? 'git.exe' : 'git',
    [
      '-C',
      dir.path,
      '-c',
      'core.fsmonitor=false',
      '-c',
      'core.untrackedCache=false',
      ...args,
    ],
    includeParentEnvironment: false,
    environment: {
      for (final entry in Platform.environment.entries)
        if (!entry.key.toUpperCase().startsWith('GIT_')) entry.key: entry.value,
      'GIT_OPTIONAL_LOCKS': '0',
      'GIT_TERMINAL_PROMPT': '0',
      'GIT_NO_LAZY_FETCH': '1',
    },
  );
  try {
    final result = await Future.wait<dynamic>([
      child.exitCode,
      child.stdout.transform(utf8.decoder).join(),
      child.stderr.drain<void>(),
      child.stdin.close(),
    ], eagerError: true).timeout(timeout);
    _require(result.first == 0 || optional && result.first == 1);
    return (result[1] as String).replaceFirst(RegExp(r'[\r\n]+$'), '');
  } finally {
    child.kill();
  }
}

extension WorkOrders on Dashboard {
  Future<String?> checkoutHead(String key) =>
      _verifiedRevision(key, allowInitial: false);

  Future<String?> _verifiedRevision(
    String key, {
    required bool allowInitial,
    bool reportOrigin = false,
  }) async {
    try {
      final profile = board.projects[key]!;
      if (profile['available'] == false) return null;
      String? path = webCheckouts[key];
      for (final name in [
        if (desktopMode || !managedCheckouts) linkFile,
        if (desktopMode) 'projects.json',
      ]) {
        final file = File(p.join(db.file.parent.path, name));
        if (!file.existsSync()) continue;
        _require(!FileSystemEntity.isLinkSync(file.path));
        final links = jsonDecode(file.readAsStringSync()) as RowData;
        _require(links.values.every((v) => v is String && p.isAbsolute(v)));
        path = links[key];
        if (path != null) break;
      }
      if (path == null || path.isEmpty) return null;
      final root = Directory(path);
      _require(
        FileSystemEntity.typeSync(p.join(path, '.git')) !=
            FileSystemEntityType.notFound,
      );
      final top = await _inspectGit(root, ['rev-parse', '--show-toplevel']);
      _require(
        Directory(top).resolveSymbolicLinksSync() ==
            root.resolveSymbolicLinksSync(),
      );
      final flutter = profile['type'].startsWith('flutter-');
      for (final push in [false, true]) {
        final url = await _inspectGit(root, [
          'remote',
          'get-url',
          if (push) '--push',
          '--all',
          'origin',
        ]);
        _ensure(
          !url.contains('\n') &&
              matchesGitOrigin(
                flutter ? url.replaceFirst(RegExp(r'/$'), '') : url,
                profile['repository'],
              ),
          'origin',
        );
      }
      final package = packageRoot(root, profile);
      if (flutter || profile['type'].startsWith('dart-')) {
        final spec = File(p.join(package.path, 'pubspec.yaml'));
        _require(spec.existsSync() && !FileSystemEntity.isLinkSync(spec.path));
        if (flutter) {
          _require(spec.lengthSync() <= 262144);
          final manifest = loadYaml(spec.readAsStringSync());
          _require(
            manifest['name'] == profile['name'] &&
                manifest['dependencies']['flutter']['sdk'] == 'flutter',
          );
        }
      }
      final sha = await _inspectGit(root, [
        'rev-parse',
        '--verify',
        '--quiet',
        'HEAD^{commit}',
      ], optional: allowInitial);
      // A linked Flutter checkout can be checked manually before
      // its first commit. A detached or broken reference is never eligible.
      if (sha.isEmpty && allowInitial && flutter) {
        final branch = await _inspectGit(root, ['symbolic-ref', 'HEAD']);
        _require(branch.startsWith('refs/heads/'));
        await _inspectGit(root, ['check-ref-format', branch]);
        final refs = await _inspectGit(root, [
          'for-each-ref',
          '--format=%(refname)',
          branch,
        ]);
        _require(refs.isEmpty);
        return '(initial)';
      }
      return RegExp(r'^[0-9a-f]{40}$').hasMatch(sha) ? sha : null;
    } on CheckFailure catch (error) {
      // Only the local check workflow distinguishes remote drift from a
      // generic revision mismatch. Other callers still get an opaque null.
      if (reportOrigin && error.code == 'origin') rethrow;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<RowData?> versionAt(int task, [int? version]) async {
    final row = (await db.rows(
      'SELECT document FROM work_orders WHERE task=? ${version == null ? "ORDER BY version DESC LIMIT 1" : "AND version=?"}',
      [task, if (version != null) version],
    )).firstOrNull;
    if (row == null) return null;
    final doc = verifyOrder(jsonDecode(row['document']));
    _require(
      doc['taskId'] == task && (version == null || doc['version'] == version),
    );
    return doc;
  }

  Future<RowData> orderRequest(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final key = data['project'], task = data['task'], action = data['action'];
    _require(
      key is String &&
          _positive(task) &&
          ['orderRead', 'orderPreview', 'orderExport'].contains(action) &&
          data.keys.every(
            {
              'action',
              'project',
              'task',
              'revision',
              'version',
              'fields',
              'preview',
            }.contains,
          ),
    );
    final profile = board.projects[key];
    if (profile == null || profile['available'] == false) throw const Denied();
    Future<RowData> authorize() async {
      final user = await identity();
      if (user['role'] != 'admin' && !user['projects'].contains(key) ||
          user['role'] == 'viewer' && action != 'orderRead')
        throw const Denied();
      return user;
    }

    final actor = await authorize();
    final head = action == 'orderRead' ? null : await checkoutHead(key);
    return db.write(() async {
      final current = await authorize();
      if (current['sid'] != actor['sid']) throw const Denied();
      final row = (await board.graph())[task];
      if (row == null || row['project'] != key) throw const Denied();
      if (action == 'orderRead') {
        final version = data['version'];
        _require(_positive(version));
        final doc = verifyOrder(await versionAt(task, version), board.projects);
        _require(doc['project'] == key);
        return {
          'document': doc,
          'changes': _changes(await versionAt(task, version - 1), doc),
          ...simulateOrder(
            doc,
            profile,
            blueprint,
            dartFactory: dartFactory && profile['type'] == 'warp-factory',
          ),
        };
      }
      if (data['revision'] is! int || data['revision'] != row['revision'])
        return {'error': 'Card modified. Update board and reopen draft.'};
      final linked = (await db.rows(
        'SELECT number FROM issue_links WHERE task=?',
        [task],
      )).firstOrNull;
      final last = await versionAt(task);
      if (last != null) _require(last['project'] == key);
      final fields =
          data['fields'] ??
          (last != null
              ? {for (final k in orderLabels.keys) k: last[k]}
              : {
                  'issue': linked?['number'].toString() ?? '',
                  'goal': row['title'],
                  'scope': row['description'],
                  'criteria': (row['checklist'] as List)
                      .map((i) => i['title'])
                      .join('\n'),
                  'limits': profile['scope'] ?? '',
                  'tests': '',
                });
      if (fields is! RowData) throw const FormatException();
      final errors = orderProblems(fields);
      if (linked != null && fields['issue'] != linked['number'].toString())
        errors.add('Source issue does not match the card.');
      if (row['archived']) errors.add('Recover Archived Card First.');
      if (row['blockers'].isNotEmpty)
        errors.add(
          "Blocked by ${row['blockers'].map((n) => '#$n').join(', ')}",
        );
      if (head == null) errors.add('Checkout missing or Git target invalid.');
      final doc = <String, dynamic>{
        'schema': orderSchema,
        'taskId': task,
        'taskRevision': row['revision'],
        'title': row['title'],
        'project': key,
        'repository': profile['repository'],
        'commit': head,
        ...fields,
      };
      final changes = _changes(last, doc);
      doc['version'] = last == null
          ? 1
          : last['version'] + (changes.isEmpty ? 0 : 1);
      doc['sha256'] = _orderHash(doc);
      final result = {
        'document': doc,
        'linked': linked != null,
        'errors': errors,
        'changes': changes,
      };
      if (action == 'orderPreview') return result;
      if (errors.isNotEmpty ||
          data['preview'] != doc['sha256'] ||
          data['fields'] == null) {
        return {
          'error': 'Preview no longer valid. Re-check input and checkout.',
        };
      }
      verifyOrder(doc, board.projects);
      if (last == null || changes.isNotEmpty) {
        await db.customStatement(
          'INSERT INTO work_orders(task,version,document) VALUES(?,?,?)',
          [task, doc['version'], orderJson(doc)],
        );
        await db.customStatement(
          'INSERT INTO task_events(task,kind,message) VALUES (?,?,?)',
          [
            task,
            'order',
            "Factory contract v${doc['version']} · ${doc['sha256']}",
          ],
        );
        await db.audit(
          current['name'],
          'task.order',
          "$task/v${doc['version']}",
        );
      }
      return result;
    });
  }
}
