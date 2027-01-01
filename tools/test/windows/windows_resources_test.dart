import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../windows/windows_resources.dart';

void main() {
  late Directory root, checkout, engine;

  File resource(Directory base, String name) =>
      File(p.joinAll([base.path, ...name.split('/')]));

  setUp(() {
    root = Directory.systemTemp.createTempSync('desktop resources ');
    addTearDown(() => root.deleteSync(recursive: true));
    checkout = Directory(p.join(root.path, 'checkout'));
    engine = Directory(p.join(root.path, 'engine'))..createSync();
    for (final name in windowsEngineResources) {
      final file = resource(checkout, name);
      file.parent.createSync(recursive: true);
      resource(Directory.current, name).copySync(file.path);
    }
  });

  test('tracked worker, skill, runner and automation definitions match the engine inventory', () async {
    final tracked = await Process.run('git', [
      'ls-files',
      '-z',
      '--',
      'factory',
    ]);
    expect(tracked.exitCode, 0);
    bool definition(String path) =>
        path == 'factory/factory.yaml' ||
        path.startsWith('factory/runners/') && path.endsWith('.yaml') ||
        path.endsWith('/automation.md') ||
        path.endsWith('/worker.md') ||
        path.endsWith('/SKILL.md');
    final definitions = (tracked.stdout as String)
        .split('\x00')
        .where(definition);
    expect(definitions, isNotEmpty);
    expect(
      windowsEngineResources.where((path) => path.startsWith('factory/')),
      unorderedEquals(definitions),
    );
  });

  test('copy only the reviewed runtime files byte for byte', () {
    for (final name in [
      'config/local.env',
      'config/board.sqlite3',
      'factory/workers/local/worker.md',
      'factory/skills/repair-policy/private.md',
      'campaigns/example.yaml',
      'apps/factory_windows/build/settings.json',
    ]) {
      resource(checkout, name)
        ..createSync(recursive: true)
        ..writeAsStringSync('private');
    }
    copyWindowsResources(checkout, engine);
    final files = engine.listSync(recursive: true).whereType<File>();
    expect(files, hasLength(windowsEngineResources.length));
    for (final name in windowsEngineResources) {
      expect(
        resource(engine, name).readAsBytesSync(),
        resource(checkout, name).readAsBytesSync(),
        reason: name,
      );
    }
    expect(() => copyWindowsResources(checkout, engine), throwsStateError);
  });

  test('missing or empty worker stops before copying resources', () {
    final worker = resource(checkout, 'factory/workers/writer/worker.md');
    worker.deleteSync();
    expect(() => copyWindowsResources(checkout, engine), throwsStateError);
    worker.createSync();
    expect(() => copyWindowsResources(checkout, engine), throwsStateError);
    expect(engine.listSync(), isEmpty);
  });

  test('linked inputs and parent directories cannot redirect staging', () {
    final policy = resource(checkout, 'config/settings.yaml');
    policy.deleteSync();
    Link(policy.path)
        .createSync(resource(checkout, 'config/projects.yaml').path);
    expect(() => copyWindowsResources(checkout, engine), throwsStateError);
    Link(policy.path).deleteSync();
    policy.writeAsStringSync('settings');
    final folder = policy.parent;
    final moved = folder.renameSync(p.join(root.path, 'other'));
    Link(folder.path).createSync(moved.path);
    expect(() => copyWindowsResources(checkout, engine), throwsStateError);
    expect(engine.listSync(), isEmpty);
  }, skip: Platform.isWindows);
}
