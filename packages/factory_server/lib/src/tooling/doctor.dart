part of '../../factory_server.dart';

/// Check the exact native SQLite provider used by the board and retrieval
/// without opening or migrating any existing profile.
Future<RowData> dartDoctor(Directory root) async {
  final checks = <String, dynamic>{'root': root.path, 'dart': Platform.version};
  Future<bool> probe(String name) async {
    final path = _tool(Platform.isWindows ? '$name.exe' : name);
    if (path == null) return false;
    try {
      return await _trialExec(path, ['--version'], root, 15) == 0;
    } on Exception {
      return false;
    }
  }

  checks['git'] = await probe('git');
  checks['gh'] = await probe('gh');
  try {
    final sdk = _FlutterInstall.read('local=${_installedFlutter().path}');
    checks['flutter'] =
        await _trialExec(
          sdk.dart,
          [sdk.snapshot, '--suppress-analytics', '--version', '--machine'],
          root,
          60,
        ) ==
        0;
  } catch (_) {
    checks['flutter'] = false;
  }
  try {
    final config = Directory(p.join(root.path, 'config'));
    final projects = parseProjectRegistry(
      File(p.join(config.path, 'projects.yaml')).readAsStringSync(),
    );
    FactoryPolicy.parse(
      File(p.join(config.path, 'settings.yaml')).readAsStringSync(),
    );
    final workspace =
        loadYaml(
              File(p.join(root.path, 'pubspec.yaml')).readAsStringSync(),
            )['workspace']
            as List;
    checks['workspace'] =
        projects.isNotEmpty &&
        [
          'packages/factory_core',
          'packages/factory_server',
          'packages/factory_cli',
          'packages/factory_quality',
          'packages/factory_browser',
          'extensions/factory_reports',
          'apps/factory_dashboard',
          'apps/factory_windows',
        ].every(
          (name) =>
              workspace.contains(name) &&
              File(p.join(root.path, name, 'pubspec.yaml')).existsSync(),
        );
  } catch (_) {
    checks['workspace'] = false;
  }
  checks['sqlite3'] = false;
  checks['fts5'] = false;
  try {
    final db = sql.sqlite3.openInMemory();
    try {
      _check(db);
      checks['sqlite3'] = true;
      db.execute('CREATE VIRTUAL TABLE probe USING fts5(text)');
      db.execute("INSERT INTO probe VALUES ('factory')");
      checks['fts5'] =
          db
              .select("SELECT rowid FROM probe WHERE probe MATCH 'factory'")
              .length ==
          1;
    } finally {
      db.close();
    }
  } catch (_) {
    /* Individual check flags identify the missing capability. */
  }
  checks['passed'] = [
    'git',
    'flutter',
    'workspace',
    'sqlite3',
    'fts5',
  ].every((key) => checks[key] == true);
  return checks;
}
