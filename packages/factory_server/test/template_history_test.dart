import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, project, out;
  late List<Directory> versions;
  File file(Directory dir, String name) => File(p.join(dir.path, name));
  void put(Directory dir, String name, String text) {
    file(dir, name)
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  void meta(
    Directory dir,
    int version,
    List<String> files, {
    Map<String, String>? rename,
  }) {
    put(
      dir,
      '.factory-template.json',
      jsonEncode({
        'source': 'notes',
        'version': '$version',
        'previous': '${version - 1}',
        'generated': files,
        if (rename != null) 'renames': rename,
      }),
    );
  }

  setUp(() {
    root = Directory(
      Directory.systemTemp
          .createTempSync('templates-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.deleteSync(recursive: true));
    versions = [
      for (var v = 1; v <= 3; v++) Directory(p.join(root.path, '$v')),
    ];
    for (final (i, dir) in versions.indexed) {
      put(dir, 'lib/a.dart', '${i + 1}');
      meta(dir, i + 1, ['lib/a.dart']);
    }
    project = Directory(p.join(root.path, 'project'));
    put(project, 'lib/a.dart', '1');
    put(project, 'lib/manual.dart', 'keep');
    out = Directory(p.join(root.path, 'output'));
  });

  test('record proven generated files once, export both revisions, leave sources alone', () {
    expect(recordTemplate(project, versions.first), {
      'source': 'notes',
      'version': '1',
      'files': 1,
    });
    expect(() => recordTemplate(project, versions.first), throwsA(anything));
    put(project, '.env.test', 'secret');
    put(project, 'build/temp', 'scratch');
    file(project, 'logo.png').writeAsBytesSync([255, 0, 1]);
    final result = exportTemplates(project, versions, out);
    expect(result['exported'], true);
    expect(result['steps'].length, 2);
    for (final folder in ['updated', 'rollback']) {
      final tree = Directory(p.join(out.path, folder));
      expect(
        file(tree, 'lib/a.dart').readAsStringSync(),
        folder == 'updated' ? '3' : '1',
      );
      expect(file(tree, 'lib/manual.dart').readAsStringSync(), 'keep');
      expect(file(tree, 'logo.png').readAsBytesSync(), [255, 0, 1]);
      expect(file(tree, '.env.test').existsSync(), isFalse);
      expect(file(tree, 'build/temp').existsSync(), isFalse);
      expect(
        jsonDecode(
          file(tree, '.factory-template.json').readAsStringSync(),
        )['version'],
        folder == 'updated' ? '3' : '1',
      );
    }
    expect(file(project, 'lib/a.dart').readAsStringSync(), '1');
    expect(
      () => exportTemplates(project, versions, out),
      throwsA(isA<Denied>()),
    );
  });
  test('origin, predecessor and destination checks reject mismatches', () {
    expect(() => recordTemplate(project, versions[1]), throwsA(isA<Denied>()));
    recordTemplate(project, versions.first);
    expect(
      () => exportTemplates(project, [versions.first, versions.last], out),
      throwsA(isA<Denied>()),
    );
    expect(
      () => exportTemplates(
        project,
        versions,
        Directory(p.join(project.path, 'out')),
      ),
      throwsA(isA<Denied>()),
    );
    for (final names in [
      ['a', 'a'],
      ['../escape'],
      ['x/.env.key'],
      ['build/a'],
      ['.factory-template.json'],
      ['missing'],
    ]) {
      meta(versions[1], 2, names);
      expect(
        () => exportTemplates(project, versions, out),
        throwsA(isA<Denied>()),
      );
    }
    expect(out.existsSync(), isFalse);
  });
  test('unresolved conflicts and concurrent changes never publish a partial export', () {
    recordTemplate(project, versions.first);
    put(project, 'lib/a.dart', 'mine');
    expect(exportTemplates(project, versions, out)['conflicts'], [
      'lib/a.dart',
    ]);
    expect(out.existsSync(), false);
    expect(
      () => exportTemplates(
        project,
        versions,
        out,
        choose: (path) {
          put(project, 'lib/manual.dart', 'updated during review');
          return 'new';
        },
      ),
      throwsA(isA<Denied>()),
    );
    expect(out.existsSync(), false);
  });
  test('rename decisions preserve old deviations, handwritten files and local deletions', () async {
    final base = versions.first, next = versions[1];
    put(project, 'lib/a.dart', 'mine');
    put(base, 'gone', 'gone');
    for (final dir in [project, base]) {
      meta(dir, 1, ['lib/a.dart', 'gone']);
    }
    put(next, 'lib/b.dart', 'fix');
    put(next, 'gone', 'gone');
    meta(next, 2, ['lib/b.dart', 'gone'], rename: {'lib/a.dart': 'lib/b.dart'});
    expect((await trialTemplate(base, project, next))['conflicts'], [
      'lib/b.dart',
    ]);
    final asked = <String>[];
    final result = await trialTemplate(
      base,
      project,
      next,
      choose: (name) {
        asked.add(name);
        return 'local';
      },
      test: (copy) async {
        expect(copy.path, isNot(project.path));
        final updated = p.basename(copy.path) == 'after';
        expect(
          file(copy, updated ? 'lib/b.dart' : 'lib/a.dart').readAsStringSync(),
          'mine',
        );
        expect(file(copy, 'lib/manual.dart').readAsStringSync(), 'keep');
        expect(file(copy, 'gone').existsSync(), false);
        return updated ? 1 : 0;
      },
    );
    expect(asked, ['lib/b.dart']);
    expect(result['restored'], true);
    expect(result['tests'], {'before': 0, 'after': 1});
    expect(result['localChanges'], {
      'gone': 'deleted',
      'lib/a.dart': 'modified',
    });
    expect(result['handwritten'], ['lib/manual.dart']);
    final resolved = exportTemplates(
      project,
      [base, next],
      out,
      choose: (_) => 'new',
    );
    expect(resolved['exported'], true);
    expect(file(out, 'updated/lib/b.dart').readAsStringSync(), 'fix');
    expect(file(out, 'rollback/lib/a.dart').readAsStringSync(), 'mine');
    expect(file(project, 'lib/b.dart').existsSync(), false);
  });
  test(
    'delete/edit conflicts never erase manual work or collide on rename',
    () async {
      recordTemplate(project, versions.first);
      meta(versions[1], 2, []);
      final result = await trialTemplate(versions.first, project, versions[1]);
      expect(result['changes'], {'lib/a.dart': 'new'});
      put(project, 'lib/a.dart', 'mine');
      expect(
        (await trialTemplate(
          versions.first,
          project,
          versions[1],
        ))['conflicts'],
        ['lib/a.dart'],
      );
      put(versions[1], 'lib/manual.dart', 'updated');
      meta(
        versions[1],
        2,
        ['lib/manual.dart'],
        rename: {'lib/a.dart': 'lib/manual.dart'},
      );
      await expectLater(
        trialTemplate(versions.first, project, versions[1]),
        throwsA(isA<Denied>()),
      );
    },
  );
  test('reject directory links inside project trees', () {
    Link(p.join(project.path, 'other')).createSync(root.path);
    expect(
      () => recordTemplate(project, versions.first),
      throwsA(isA<Denied>()),
    );
  }, skip: Platform.isWindows);
}
