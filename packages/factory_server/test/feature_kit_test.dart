import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:factory_reports/factory_reports.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, project;
  File file(String name) => File(p.join(project.path, name));
  void write(String name, String text) => file(name)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);
  Future<RowData> generate(
    String name, {
    bool apply = true,
    String profile = 'feature',
  }) => generateFeature(project, name, apply: apply, profile: profile);
  setUp(() async {
    root = await Directory.systemTemp.createTemp('feature kit ');
    project = Directory(p.join(root.path, 'app'))..createSync();
    write('pubspec.yaml', 'name: notes\n');
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test(
    'identifier, preview, override and repeat follow the generator contract',
    () async {
      expect(featureIdentifier('ÖffneStraße'), 'oeffne_strasse');
      expect(featureIdentifier('crème brûlée'), 'creme_brulee');
      expect(() => featureIdentifier('../123'), throwsFormatException);
      expect(
        (await generate('Order List', apply: false))['pending'],
        hasLength(5),
      );
      expect(project.listSync(), hasLength(1));
      expect((await generate('Order List'))['written'], hasLength(5));
      expect(
        file('test/features/order_list/page_test.dart').readAsStringSync(),
        contains('overrideWithValue'),
      );
      expect(await generate('Order List'), {
        'pending': [],
        'conflicts': [],
        'written': [],
      });
    },
  );
  test('module templates match Python bytes for Riverpod, route and translation keys', () async {
    final files =
        (await generate('Note List', profile: 'module'))['written']
            as List<String>;
    expect({
      for (final path in files)
        path: sha256.convert(file(path).readAsBytesSync()).toString(),
    }, jsonDecode(File('test/fixtures/feature_files.json').readAsStringSync()));
    expect(
      (await generate('Note List', profile: 'module'))['pending'],
      isEmpty,
    );
  });
  test('conflicting source blocks all writes', () async {
    const old = 'lib/modules/notes/page.dart';
    write(old, 'custom');
    expect((await generate('notes', profile: 'module'))['conflicts'], [old]);
    expect(file(old).readAsStringSync(), 'custom');
    expect(file('lib/modules/notes/repository.dart').existsSync(), isFalse);
  });
  test('late parent collision cannot leave source or tests behind', () async {
    write('factory', 'reserved');
    final report = await generate('notes');
    expect(report['conflicts'], hasLength(2));
    expect(report['written'], isEmpty);
    expect(project.listSync(), hasLength(2));
  });
  test(
    'custom localization path and other feature proposals both block writes',
    () async {
      write('l10n.yaml', 'arb-dir: strings');
      write('strings/de.arb', '{"cartRetry":"Neu"}');
      write('factory/proposals/other/keys.json', '["cartTitle"]');
      final report = await generate('cart');
      expect(report['conflicts'], [
        'strings/de.arb',
        'factory/proposals/other/keys.json',
      ]);
      expect(report['written'], isEmpty);
      expect(Directory(p.join(project.path, 'lib')).existsSync(), isFalse);
    },
  );
  test('external and linked language paths rejected', () async {
    for (final path in ['../private', r'C:\other', '/outside']) {
      write('l10n.yaml', 'arb-dir: $path');
      await expectLater(generate('cart'), throwsA(isA<Denied>()));
    }
    if (!Platform.isWindows) {
      write('l10n.yaml', 'arb-dir: linked');
      Link(file('linked').path).createSync(root.path);
      await expectLater(generate('cart'), throwsA(isA<Denied>()));
      write('l10n.yaml', 'arb-dir: i18n');
      Link(file('lib').path).createSync(root.path);
      expect((await generate('cart'))['written'], isEmpty);
    }
  });
  test(
    'isolated patch, custom edits, exact replay and verified reverse',
    () async {
      Future<String> git(List<String> args) async {
        final r = await Process.run('git', [
          '-c',
          'user.name=t',
          '-c',
          'user.email=t@example.invalid',
          ...args,
        ], workingDirectory: project.path);
        expect(r.exitCode, 0, reason: r.stderr as String);
        return (r.stdout as String).trim();
      }

      await git(['init', '-q']);
      await git(['add', '.']);
      await git(['commit', '-qm', 'fixture']);
      write('local', 'private');
      Future<RowData> patch(String name, [RowData? edits]) => featurePatch(
        project,
        'Inbox',
        42,
        Directory(p.join(root.path, name)),
        edits: edits,
      );
      final first = await patch('one');
      final second = await patch('two');
      expect(first['patchSha256'], second['patchSha256']);
      expect(first['rollback'], true);
      final data = File(p.join(root.path, 'one', 'feature.patch'))
          .readAsBytesSync();
      expect(sha256.convert(data).toString(), first['patchSha256']);
      expect(utf8.decode(data), isNot(contains('private')));
      final third = await patch('three', {
        'lib/features/inbox/repository.dart': 'class Custom {}\n',
      });
      expect(third['tree'], isNot(first['tree']));
      for (final name in ['../outside', 'factory/proposals/inbox/keys.json']) {
        await expectLater(
          patch('four', {name: 'edit'}),
          throwsA(isA<Denied>()),
        );
      }
      await expectLater(patch('one'), throwsA(isA<Denied>()));
      await expectLater(patch('app/inside'), throwsA(isA<Denied>()));
      expect(await git(['status', '--porcelain']), '?? local');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test('patch observations require exact evidence, known costs and independent feedback', () async {
    write('feature.patch', 'test');
    final digest = sha256.convert(utf8.encode('test')).toString();
    write(
      'report.json',
      jsonEncode({
        'patchSha256': digest,
        'issue': 1,
        'base': 'a',
        'durationMs': 15,
        'rollback': true,
      }),
    );
    final row = <String, dynamic>{
      'patch': digest,
      'issue': 1,
      'base': 'a',
      'author': 'a',
      'reviewer': 'A',
      'targets': {'windows': false},
      'costs': {'host': '0.10', 'time': null},
      'currency': 'EUR',
      'blockers': [],
    };
    final result = await inspectPatchCost(project, row);
    expect(result['blockers'], [
      'incomplete costs',
      'two platforms',
      'independent feedback',
    ]);
    expect(result['knownSubtotal'], '0.10');
    expect(result['missingCosts'], ['time']);
    expect(result['release'], isNull);
    write('feature.patch', 'changed');
    await expectLater(inspectPatchCost(project, row), throwsFormatException);
  });
  test(
    'both generator layouts leave no changes after a committed repeat',
    () async {
      Future<String> git(List<String> args) async {
        final r = await Process.run('git', [
          '-c',
          'user.name=Demo',
          '-c',
          'user.email=demo@example.invalid',
          '-c',
          'core.autocrlf=false',
          ...args,
        ], workingDirectory: project.path);
        expect(r.exitCode, 0, reason: r.stderr.toString());
        return r.stdout.toString();
      }

      await git(['init', '-q']);
      for (final profile in ['module', 'feature']) {
        final label = 'New entries $profile',
            key = 'new_entries_$profile',
            parent = '${profile}s';
        final first = await generate(label, profile: profile);
        expect(first['written'], hasLength(5));
        String read(String name) => file(p.fromUri(name)).readAsStringSync();
        expect(
          read('lib/$parent/$key/repository.dart'),
          contains('abstract interface class'),
        );
        expect(
          read('lib/$parent/$key/page.dart'),
          contains('FutureProvider.autoDispose'),
        );
        expect(
          read('test/$parent/$key/page_test.dart'),
          contains('overrideWithValue'),
        );
        expect(read('factory/proposals/$key/route.txt'), contains('GoRoute('));
        expect(
          (jsonDecode(read('factory/proposals/$key/keys.json')) as List)
              .toSet(),
          hasLength(3),
        );
        await git(['add', '.']);
        await git(['commit', '-qm', profile]);
        expect((await generate(label, profile: profile))['written'], isEmpty);
        expect(await git(['status', '--porcelain']), '');
        expect(await git(['diff', 'HEAD']), '');
      }
    },
  );
}
