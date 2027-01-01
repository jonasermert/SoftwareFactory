import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:factory_reports/lab.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, project, destination;
  late String head;
  late Map<String, dynamic> plan, call;
  File file(String name) => File(p.join(project.path, p.fromUri(name)));
  Future<String> git(List<String> args) async {
    final result = await Process.run('git', [
      '-c',
      'user.name=Tests',
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'core.autocrlf=false',
      ...args,
    ], workingDirectory: project.path);
    expect(result.exitCode, 0, reason: result.stderr);
    return result.stdout.toString().trim();
  }

  setUp(() async {
    final temp = await Directory.systemTemp.createTemp('worker inputs ');
    root = Directory(temp.resolveSymbolicLinksSync());
    project = Directory(p.join(root.path, 'app'))..createSync();
    destination = Directory(p.join(root.path, 'bundle'));
    await git(['init', '-q']);
    for (final e in {
      'pubspec.yaml': 'name: sample',
      'lib/main.dart': 'void main() {}\n',
      'app/pubspec.yaml': 'name: child',
      'CODEOWNERS': '* @default\n/app/ @child',
      'app/lib/alt.dart': 'Future<void> main() async {}',
      'app/ios/fastlane/Fastfile': '# review',
      'app/prepare.PS1': '# review',
      'app/.ENV.local': 'hidden',
      'app/secrets.dart': 'void main() {}',
    }.entries) {
      file(e.key)
        ..createSync(recursive: true)
        ..writeAsStringSync(e.value);
    }
    file('lib/raw.bin').writeAsBytesSync([0, 255, 1, 13, 10]);
    await git(['add', '-f', '.']);
    await git(['commit', '-qm', 'fixture']);
    head = await git(['rev-parse', 'HEAD']);
    call = {
      'tool': 'read',
      'files': ['lib/main.dart', 'lib/raw.bin'],
      'from': 'owner',
      'cost': 1,
      'seconds': 1,
    };
    plan = {
      'job': 'a',
      'role': 'test',
      'commit': head,
      'cursor': 0,
      'roles': {
        'test': {
          'paths': ['lib', 'app'],
          'tools': ['read'],
          'limit': 3,
          'timeout': 10,
        },
      },
      'sources': [],
      'calls': [call],
      'elapsed': 0,
      'spent': 0,
      'contextBudget': 2,
      'questions': [],
    };
  });
  tearDown(() => root.delete(recursive: true));

  Future<Map> stage({
    int limit = 1024,
    Duration Function()? elapsed,
    String? approval,
    Directory? out,
  }) => stageWorkerInputs(
    project,
    plan,
    out ?? destination,
    approved: approval ?? workerScope(plan)['sha256'],
    limit: limit,
    elapsed: elapsed,
  );

  test(
    'only committed sources and binary bytes are exported without Git metadata',
    () async {
      file('lib/main.dart').writeAsStringSync('local edits');
      final report = await stage();
      final bytes = utf8.encode('void main() {}\n');
      expect(
        report['files']['lib/main.dart'],
        sha256.convert(bytes).toString(),
      );
      expect(report['bytes'], bytes.length + 5);
      expect(Directory(p.join(destination.path, '.git')).existsSync(), false);
      expect(
        File(p.join(destination.path, 'lib', 'raw.bin')).readAsBytesSync(),
        [0, 255, 1, 13, 10],
      );
      expect(file('lib/main.dart').readAsStringSync(), 'local edits');
      await expectLater(stage(), throwsA(isA<Denied>()));
    },
  );
  test('failure after the first file cleans up and refuses existing or internal targets', () async {
    await expectLater(stage(limit: 16), throwsA(isA<Denied>()));
    await expectLater(
      stage(out: Directory(p.join(project.path, 'private'))),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      stage(elapsed: () => const Duration(seconds: 11)),
      throwsA(isA<TimeoutException>()),
    );
    expect(root.listSync().map((e) => e.path), [project.path]);
  });
  test(
    'deny drift, excluded paths, untracked data and changes to head',
    () async {
      await expectLater(stage(approval: '0' * 64), throwsA(isA<Denied>()));
      file('lib/new.dart').writeAsStringSync('secret');
      for (final name in [
        'app/.ENV.local',
        'app/secrets.dart',
        'lib/new.dart',
        'outside.txt',
      ]) {
        call['files'] = [name];
        await expectLater(stage(), throwsA(isA<Denied>()));
      }
      call['files'] = ['lib/main.dart'];
      await git(['commit', '--allow-empty', '-qm', 'new']);
      await expectLater(stage(), throwsA(isA<Denied>()));
      expect(destination.existsSync(), false);
    },
  );
  test('inspect nested packages and CODEOWNERS at HEAD, patch only missing newline', () async {
    final first = await inspectCommittedProject(project);
    file('app/lib/alt.dart').writeAsStringSync('local edits');
    expect(await inspectCommittedProject(project), first);
    expect(first['excluded'], 2);
    expect(first['review'], ['app/ios/fastlane/Fastfile', 'app/prepare.PS1']);
    final packages = {for (final row in first['packages']) row['package']: row};
    expect(packages['child']['owners'], ['@child']);
    expect(packages['child']['entrypoints'], ['app/lib/alt.dart']);
    expect(packages['sample']['entrypoints'], ['lib/main.dart']);
    expect(await newlinePatch(project, head, 'lib/main.dart'), '');
    final patch = await newlinePatch(project, head, 'app/lib/alt.dart');
    final diff = File(p.join(root.path, 'fix.diff'))..writeAsStringSync(patch);
    await git(['apply', '--cached', '--check', diff.path]);
    expect(file('app/lib/alt.dart').readAsStringSync(), 'local edits');
    await expectLater(
      newlinePatch(project, head, 'app/secrets.dart'),
      throwsA(isA<Denied>()),
    );
  });
  test(
    'routing uses the closest team and protects unknown or dirty workspaces',
    () async {
      final data = <String, dynamic>{
        'folders': {
          'app': {'owner': 'ops', 'commit': head},
        },
        'assigned': [],
        'teams': {'lib': 'ui', 'lib/data': 'db'},
        'conflicts': ['lib/data/a.dart', 'other'],
      };
      final initial = await reviewWorkspaces(root, data);
      expect(initial['workspaces'].single['protected'], false);
      expect(initial['handoff'], {
        'db': ['lib/data/a.dart'],
        'unassigned': ['other'],
      });
      file('scratch').writeAsStringSync('private');
      expect(
        (await reviewWorkspaces(root, data))['workspaces'].single['reasons'],
        ['local-files'],
      );
      expect(file('scratch').readAsStringSync(), 'private');
      data['conflicts'] = ['../outside'];
      await expectLater(reviewWorkspaces(root, data), throwsA(isA<Denied>()));
    },
  );
  test('last owner rule clears earlier assignments and local changes stay out of an independent clone', () async {
    file('.github/CODEOWNERS')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '# owners\n* @baseline\n/app/ @updated\n/app/pubspec.yaml  # no owner\n',
      );
    await git(['add', '.github/CODEOWNERS']);
    await git(['commit', '-qm', 'ownership']);
    final other = Directory(p.join(root.path, 'separate'));
    await git([
      'clone',
      '--no-local',
      '-c',
      'core.autocrlf=false',
      '.',
      other.path,
    ]);
    file('not_tracked.dart').writeAsStringSync('void main() {}');
    file('app/lib/alt.dart').writeAsStringSync('local changes');
    final report = await inspectCommittedProject(project);
    expect(await inspectCommittedProject(other), report);
    final packages = {
      for (final row in report['packages']) row['package']: row,
    };
    expect(packages['child']['owners'], isEmpty);
    expect(packages['child']['analysis'], ['dart', 'analyze', '.']);
    expect(packages['sample']['owners'], ['@baseline']);
    expect(packages['sample']['entrypoints'], ['lib/main.dart']);
    final text = await newlinePatch(
      project,
      report['commit'],
      'app/lib/alt.dart',
    );
    final patchFile = File(p.join(root.path, 'edit.diff'))
      ..writeAsStringSync(text);
    await git(['-C', other.path, 'apply', patchFile.path]);
    expect(
      File(p.join(other.path, 'app', 'lib', 'alt.dart')).readAsStringSync(),
      'Future<void> main() async {}\n',
    );
    await git(['-C', other.path, 'commit', '-qam', 'newline']);
    final updated = await inspectCommittedProject(other);
    expect(updated['tree'], isNot(report['tree']));
    expect(
      await newlinePatch(other, updated['commit'], 'app/lib/alt.dart'),
      '',
    );
    expect(file('app/lib/alt.dart').readAsStringSync(), 'local changes');
    await expectLater(
      newlinePatch(project, report['commit'], '../bad.dart'),
      throwsA(isA<Denied>()),
    );
  });
}
