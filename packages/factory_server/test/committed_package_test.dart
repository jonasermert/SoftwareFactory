import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late String head;
  late Set<String> copies;
  File file(String name) => File(p.join(root.path, name));
  Future<String> git(List<String> args) async {
    final r = await Process.run('git', [
      '-c',
      'user.name=Tests',
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'core.autocrlf=false',
      ...args,
    ], workingDirectory: root.path);
    expect(r.exitCode, 0, reason: r.stderr.toString());
    return r.stdout.toString().trim();
  }

  setUp(() async {
    copies = {};
    root = Directory(
      Directory.systemTemp
          .createTempSync('package source ')
          .resolveSymbolicLinksSync(),
    );
    file('pubspec.yaml').writeAsStringSync('name: sample');
    file('README.md').writeAsStringSync(
      '\x60\x60\x60dart check\r\nvoid main()=>oldApi();\r\n\x60\x60\x60\n',
    );
    await git(['init', '-q']);
    await git(['add', '.']);
    await git(['commit', '-qm', 'fixture']);
    head = await git(['rev-parse', 'HEAD']);
  });
  tearDown(() {
    root.deleteSync(recursive: true);
    for (final path in copies) {
      expect(Directory(path).existsSync(), isFalse);
    }
  });

  Future<(int, String)> command(List<String> args, Directory copy) async {
    expect(copy.path, isNot(root.path));
    copies.add(copy.path);
    switch (args.first) {
      case '--version':
        return (0, 'Dart SDK version: 3.9.0 (stable)');
      case 'pub':
        if (args[1] == 'get') {
          expect(args, ['pub', 'get', '--offline']);
          return (0, '');
        }
        expect(args, ['pub', 'publish', '--dry-run']);
        return (1, 'hint\nWarning: description missing');
      case 'format':
        return (0, '');
      case 'analyze':
        expect(args[1], '--fatal-infos');
        expect(File(args.last).readAsStringSync(), contains('oldApi'));
        return (3, '');
      case 'doc':
        expect(args[1], '--output');
        final dest = Directory(args.last)..createSync();
        File(p.join(dest.path, 'index.html')).createSync();
        return (
          0,
          'warning: unresolved doc reference [Removed] in Sample.load',
        );
      case 'run':
        expect(args, [
          'run',
          'build_runner',
          'build',
          '--delete-conflicting-outputs',
        ]);
        File(p.join(copy.path, 'out.g.dart')).writeAsStringSync('generated');
        return (0, '');
      default:
        fail('Unexpected package command');
    }
  }

  Future<RowData> check(
    String action, {
    String version = '3.9.0',
    bool trusted = true,
    PackageCommand? run,
  }) => inspectPackage(
    root,
    version,
    action,
    trusted: trusted,
    run: run ?? command,
  );
  test(
    'all four findings come from a detached copy of the exact selected commit',
    () async {
      for (final entry in {
        'snippets': [
          ['snippet_1.dart', 'analyze', 3],
        ],
        'generate': ['?? out.g.dart'],
        'doc': ['warning: unresolved doc reference [Removed] in Sample.load'],
        'publish-preview': [
          [2, 'Warning: description missing'],
        ],
      }.entries) {
        final report = await check(entry.key);
        expect(report['passed'], false);
        expect(report['findings'], entry.value);
        expect(report['commit'], head);
        expect(report['sdk'], '3.9.0');
        expect(report['action'], entry.key);
        if (entry.key == 'doc') expect(report['index'], true);
        expect(await git(['status', '--porcelain']), '');
      }
      expect(copies, hasLength(4));
    },
  );
  test(
    'clean generation passes and empty failed publish preview stays visible',
    () async {
      final clean = await check(
        'generate',
        run: (args, copy) async =>
            args.first == 'run' ? (0, '') : command(args, copy),
      );
      expect(clean['passed'], isTrue);
      final preview = await check(
        'publish-preview',
        run: (args, copy) async =>
            args.contains('publish') ? (1, '') : command(args, copy),
      );
      expect(preview['findings'], ['dry-run failed']);
      expect(preview['exitCode'], 1);
    },
  );
  test('refuse untrusted, unexpected, dirty and wrong SDK work before crossing the next gate', () async {
    final denied = throwsA(isA<Denied>());
    await expectLater(check('doc', trusted: false), denied);
    await expectLater(check('publish'), denied);
    expect(copies, isEmpty);
    await expectLater(check('generate', version: '3.9.1'), denied);
    file('new').createSync();
    await expectLater(check('generate'), denied);
    expect(copies, hasLength(1));
  });
  test('do not follow a linked README or overwrite an existing documentation target', () async {
    final dest = Directory(p.join(root.path, 'factory_doc'))..createSync();
    File(p.join(dest.path, 'index.html')).writeAsStringSync('original');
    if (!Platform.isWindows) {
      file('README.md').deleteSync();
      Link(file('README.md').path).createSync('pubspec.yaml');
    }
    await git(['add', '-A']);
    await git(['commit', '-qm', 'output']);
    await expectLater(check('doc'), throwsA(isA<Denied>()));
    if (!Platform.isWindows)
      await expectLater(check('snippets'), throwsA(isA<Denied>()));
    expect(
      File(p.join(dest.path, 'index.html')).readAsStringSync(),
      'original',
    );
    expect(await git(['status', '--porcelain']), '');
  });
}
