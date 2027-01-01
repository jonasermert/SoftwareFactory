part of '../../factory_server.dart';

/// Build both demo cards in a fresh private directory and publish only after
/// the transaction has committed and the database has closed. No credentials,
/// repository links, workers or background services are created.
Future<void> seedTrainingBoard(
  Directory root,
  Directory destination, {
  String project = 'softwarefactory',
}) async {
  final catalog = parseProjectRegistry(
    File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
  );
  _allowed(
    catalog.containsKey(project) && catalog[project]!['available'] != false,
    'Unknown or unavailable project',
  );
  final target = Directory(p.normalize(destination.absolute.path));
  _allowed(_featureType(target.path) == FileSystemEntityType.notFound);
  await target.parent.create(recursive: true);
  final stage = await target.parent.createTemp('.factory-board-');
  try {
    await Directory(p.join(stage.path, 'runs')).create();
    final db = await BoardStore.open(stage);
    try {
      final board = TaskBoard(db, catalog, {});
      await db.write(() async {
        for (final task in [
          {
            'title': 'Probe · Reading the setup check',
            'description':
                'Opening projects → Set up and check the instructions.',
            'checklist': [
              {'title': 'Notes checked', 'done': false},
              {'title': 'Expected result described', 'done': false},
            ],
          },
          {
            'title': 'Probe · Flutter-Tests planen',
            'description': 'Choose a widget and describe the expected state of empty data.',
          },
        ]) {
          await board.change(
            {
              'project': project,
              'labels': ['demo'],
              ...task,
            },
            {'name': 'system', 'role': 'admin'},
          );
        }
      });
    } finally {
      await db.close();
    }
    _moveNew(stage, target);
  } finally {
    if (stage.existsSync()) await stage.delete(recursive: true);
  }
}

Future<RowData> desktopRehearsal(Directory root, Directory state) async {
  await seedTrainingBoard(root, state);
  final app = await Dashboard.open(root, state, desktopMode: true);
  try {
    final session = DesktopSession(app);
    final credentials = {
      'name': 'admin',
      'password': base64Url.encode(_random(32)),
    };
    Future<RowData> call(
      String path, [
      RowData data = const {},
      int status = 200,
    ]) async {
      final response = await session.dispatch(
        jsonEncode({'path': path, 'body': jsonEncode(data)}),
      );
      _allowed(response['status'] == status, 'Desktop $path failed');
      return response['body'] as RowData;
    }

    _allowed((await call('snapshot', {}, 401))['error'] == 'setup');
    await call('setup', credentials);
    final baseline = (await call('snapshot'))['tasks'] as List;
    _allowed(baseline.length == 2);
    final backups =
        (await call('storage', {'action': 'backup'}))['backups'] as List;
    final name = backups.singleWhere(
      (e) => e['file'].startsWith('manual-'),
    )['file'];
    await call('tasks', {
      'project': 'softwarefactory',
      'title': 'Temporary change',
    });
    _allowed((await call('snapshot'))['tasks'].length == 3);
    await call('storage', {'action': 'restore', 'file': name, 'confirm': true});
    await call('snapshot', {}, 401);
    await call('login', credentials);
    _allowed(
      const DeepCollectionEquality().equals(
        (await call('snapshot'))['tasks'],
        baseline,
      ),
    );
    _allowed(
      (await call('storage', {'action': 'status'}))['integrity'] == true,
    );
    return {
      'host': _labHost,
      'adapter': 'windows',
      'fresh': true,
      'restored': baseline.length,
      'sessionInvalidated': true,
    };
  } finally {
    await app.close();
  }
}

Future<RowData> runnerRehearsal(Directory root) async {
  final temp = await Directory.systemTemp.createTemp('factory-node-rehearsal-');
  try {
    final app = await Dashboard.open(root, temp, desktopMode: true);
    try {
      final jobs = _Jobs(app, 'test');
      await app.db.write(() async {
        await jobs.save('machine', 'node', {
          'id': 'node',
          'slots': 2,
          'free': 0,
        });
        for (final state in ['leased', 'remote']) {
          await jobs.save('run', state, {
            'id': state,
            'state': state,
            'task': 1,
            'version': 1,
            'created': 0,
            'results': {},
            'node': 'node',
            'lease': 'test',
            'until': 60,
          });
        }
        await jobs.expire(59);
        _allowed((await jobs.get('run', 'remote'))?['state'] == 'remote');
        await jobs.expire(60);
        await jobs.expire(61);
      });
    } finally {
      await app.close();
    }
    final reopened = await Dashboard.open(root, temp, desktopMode: true);
    try {
      final jobs = _Jobs(reopened, 'test');
      final result = <String, dynamic>{
        for (final job in await jobs.all('run')) job['id']: job['state'],
      };
      _allowed(
        result.length == 2 &&
            result['leased'] == 'waiting' &&
            result['remote'] == 'interrupted' &&
            (await jobs.get('machine', 'node'))?['free'] == 1,
      );
      return result;
    } finally {
      await reopened.close();
    }
  } finally {
    await temp.delete(recursive: true);
  }
}
