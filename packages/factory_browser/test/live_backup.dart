import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Restore a real reference export exclusively into a second disposable board.
/// Neither the source profile nor its live database is opened by the importer.
Future<void> checkReferenceExport(
  Directory scratch,
  String name,
  String digest,
  Map expected,
) async {
  final root = Directory('../..').absolute;
  final source = scratch
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .singleWhere(
        (entry) =>
            p.basename(entry.path) == name &&
            p.basename(entry.parent.path) == 'backups',
      );
  String hash(File f) => sha256.convert(f.readAsBytesSync()).toString();
  expect(hash(source), digest);
  final profile = Directory.systemTemp.createTempSync('dart-restore-');
  addTearDown(() => profile.deleteSync(recursive: true));
  final target = await Dashboard.open(root, profile, desktopMode: true);
  const credentials = {
    'name': 'targetadmin',
    'password': 'only-a-fixture-password',
  };
  late final String token;
  try {
    await target.access.bootstrap(
      credentials['name']!,
      credentials['password']!,
    );
    token = (await target.access.login(credentials)).token;
    final actor = await target.access.current(token, null);
    await target.db.write(
      () => target.board.change({
        'project': 'softwarefactory',
        'title': 'Prior state',
      }, actor),
    );
  } finally {
    await target.close();
  }
  final folder = Directory(p.join(profile.path, 'backups'))..createSync();
  final archive = source.copySync(p.join(folder.path, name));
  final sidecar = File(p.setExtension(source.path, '.sha256'));
  expect(sidecar.readAsStringSync().trim(), digest);
  sidecar.copySync(p.setExtension(archive.path, '.sha256'));
  final live = File(p.join(profile.path, 'board.sqlite3'));
  final before = hash(live);
  await expectLater(
    restoreOfflineBoard(root, profile, name, '0' * 64, confirm: true),
    throwsFormatException,
  );
  expect(hash(live), before);
  final trial = await restoreOfflineBoard(root, profile, name, digest);
  expect(trial['tasks'], 2);
  expect(trial['comments'], 1);
  expect(hash(live), before);
  final result = await restoreOfflineBoard(
    root,
    profile,
    name,
    digest,
    confirm: true,
  );
  expect(result['signedOut'], true);
  final restored = await Dashboard.open(root, profile, desktopMode: true);
  try {
    await expectLater(
      restored.access.current(token, null),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      restored.access.login(credentials),
      throwsA(isA<Denied>()),
    );
    final session = await restored.access.login({
      'name': 'admin',
      'password': 'test-only-password',
    });
    final actor = await restored.access.current(session.token, null);
    expect(actor['display'], 'Prüfer · admin');
    final tasks = (await restored.board.read(actor))['tasks'] as List;
    expect(tasks, hasLength(2));
    expect(
      tasks.any(
        (task) =>
            task['project'] == 'demoexpenses' && task['title'] == 'excluded',
      ),
      isTrue,
    );
    final task = tasks.singleWhere((t) => t['id'] == expected['id']);
    for (final key in [
      'title',
      'project',
      'revision',
      'due',
      'priority',
      'labels',
      'description',
      'category',
      'checklist',
      'events',
    ]) {
      expect(task[key], expected[key], reason: key);
    }
  } finally {
    await restored.close();
  }
  final safety = File(p.join(folder.path, result['safety']));
  await restoreOfflineBoard(
    root,
    profile,
    p.basename(safety.path),
    hash(safety),
    confirm: true,
  );
  final rolledBack = await Dashboard.open(root, profile, desktopMode: true);
  try {
    final session = await rolledBack.access.login(credentials);
    final actor = await rolledBack.access.current(session.token, null);
    expect(
      (await rolledBack.board.read(actor))['tasks'].single['title'],
      'Prior state',
    );
  } finally {
    await rolledBack.close();
  }
  expect(hash(archive), digest);
  expect(hash(source), digest);
}
