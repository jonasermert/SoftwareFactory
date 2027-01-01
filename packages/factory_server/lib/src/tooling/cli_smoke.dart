part of '../../factory_server.dart';

/// Exercise only a caller-selected trusted native executable. Writes are
/// restricted to a generated project and an ephemeral administrator profile.
Future<RowData> smokeCli(Directory root, File binary) async {
  _allowed(
    p.isAbsolute(binary.path) && binary.existsSync(),
    'Check the CLI executable.',
  );
  final temp = Directory(
    Directory.systemTemp
        .createTempSync('factory-cli-smoke-')
        .resolveSymbolicLinksSync(),
  );
  try {
    final repo = Directory(p.join(temp.path, 'sample'))..createSync();
    final state = Directory(p.join(temp.path, 'profile'));
    await _privateDirectory(state);
    const key = 'fixture';
    File(p.join(repo.path, 'pubspec.yaml')).writeAsStringSync(
      'name: factory_sample\nversion: 1.0.0\nenvironment:\n  sdk: ^3.13.0\n'
      'dependencies:\n  flutter:\n    sdk: flutter\n',
    );
    for (final args in [
      ['init', '-q'],
      ['add', 'pubspec.yaml'],
      ['commit', '-qm', 'fixture'],
      [
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/factory-smoke-fixture.git',
      ],
    ]) {
      _allowed(
        await _candidateGit(repo, args) == 0,
        'Cannot create fixture checkout.',
      );
    }
    File(p.join(state.path, 'checkouts.json'))
        .writeAsStringSync(jsonEncode({key: repo.path}));
    final app = await Dashboard.open(
      root,
      state,
      desktopMode: true,
      terminalEnvironment: {
        ...Platform.environment,
        'FACTORY_CLI': binary.path,
        'FACTORY_CLI_WRITE': key,
        'FACTORY_CLI_TRUSTED': '',
        'FACTORY_GITHUB': '',
        'FACTORY_KNOWLEDGE': '',
      },
    );
    try {
      app.board.projects[key] = <String, dynamic>{
        'name': 'factory_sample',
        'type': 'flutter-app',
        'repository': 'sample_apps/factory-smoke-fixture',
      };
      final session = DesktopSession(app);
      Future<RowData> dispatch(String path, RowData body) async {
        final result = await session.dispatch(
          jsonEncode({'path': path, 'body': jsonEncode(body)}),
        );
        _allowed(result['status'] == 200, 'CLI smoke request failed.');
        return result['body'];
      }

      await dispatch('setup', {'name': 'admin', 'password': _secret()});
      Future<RowData> action(String op, {String? command, String? id}) =>
          dispatch('overview', {
            'action': 'cli',
            'op': op,
            'project': key,
            if (command != null) 'command': command,
            if (id != null) 'id': id,
          });
      Future<RowData> run(String command, {String expected = 'passed'}) async {
        var row = await action('start', command: command);
        final clock = Stopwatch()..start();
        while (row['state'] == 'running') {
          if (clock.elapsed > const Duration(seconds: 45)) {
            await action('cancel', id: row['id']);
            throw TimeoutException('CLI smoke');
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
          row = await action('poll', id: row['id']);
        }
        _allowed(
          row['state'] == expected && row['code'] == 0,
          'Unexpected CLI command state.',
        );
        return row;
      }

      final version = await run('cli --version');
      await run('cli info --format json');
      await run('cli generate model user_profile --dry-run');
      final target = File(
        p.join(repo.path, 'lib', 'models', 'user_profile.dart'),
      );
      _allowed(_featureType(target.path) == FileSystemEntityType.notFound);
      final preview = await run(
        'cli generate model user_profile',
        expected: 'preview',
      );
      _allowed(
        _featureType(target.path) == FileSystemEntityType.notFound &&
            preview['output'].contains('user_profile.dart'),
        'Preview error',
      );
      final receipt = await action('confirm', id: preview['id']);
      _allowed(
        receipt['state'] == 'applied' &&
            _featureText(target).contains('class UserProfile'),
        'Model missing',
      );
      return {
        'version': String.fromCharCodes(
          (version['output'] as String).trim().runes.take(120),
        ),
        'project': 'factory_sample',
        'info': true,
        'dryRun': true,
        'preview': true,
        'applied': true,
      };
    } finally {
      await app.close();
    }
  } finally {
    await temp.delete(recursive: true);
  }
}
