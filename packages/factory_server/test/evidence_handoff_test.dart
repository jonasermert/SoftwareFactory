import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, source;
  late RowData row, plan;
  Directory dir(String name) => Directory(p.join(root.path, name));
  File file(Directory folder, String name) => File(p.join(folder.path, name));
  final rejected = throwsA(isA<Denied>());
  const name = 'summary.md';
  final digest = sha256.convert(utf8.encode(name)).toString();
  setUp(() {
    root = Directory(
      Directory.systemTemp.createTempSync('proof-').resolveSymbolicLinksSync(),
    );
    source = dir('src')..createSync();
    file(source, name).writeAsStringSync(name);
    file(source, 'review.md').writeAsStringSync('review.md');
    row = {
      'project': 'a',
      'finished': 1,
      'approved': true,
      'complete': true,
      'referenced': false,
      'name': name,
      'sha256': digest,
    };
    plan = {
      'project': 'a',
      'before': 2,
      'entries': [row],
    };
  });
  tearDown(() => root.deleteSync(recursive: true));

  test(
    'only approved completed evidence before the deadline travels',
    () async {
      plan['entries'] = [
        row,
        for (final fields in [
          {'referenced': true},
          {'complete': false},
          {'approved': false},
          {'approved': 1},
          {'project': 'b'},
          {'finished': 2},
        ])
          {...row, 'name': 'review.md', ...fields},
      ];
      final first = await stageEvidence(source, plan, dir('first'));
      expect(first, {
        'project': 'a',
        'cacheHit': false,
        'files': {name: digest},
      });
      expect(
        jsonDecode(file(dir('first'), 'manifest.json').readAsStringSync()),
        first,
      );
      final cache = Directory(p.join(dir('first').path, 'data'));
      expect(file(cache, 'review.md').existsSync(), isFalse);
      Future<bool> hit(String target) async => (await stageEvidence(
        source,
        plan,
        dir(target),
        cache: cache,
      ))['cacheHit'];
      expect(await hit('copy'), isTrue);
      file(cache, name).writeAsStringSync('corrupt');
      expect(await hit('rebuilt'), isFalse);
      file(cache, name).writeAsStringSync(name);
      file(cache, 'extra.txt').writeAsStringSync('private');
      expect(await hit('extra'), isFalse);
      for (final d in ['extra', 'copy', 'rebuilt']) {
        final data = Directory(p.join(dir(d).path, 'data'));
        expect(file(data, name).readAsStringSync(), name);
        expect(data.listSync(), hasLength(1));
      }
      expect(file(source, name).readAsStringSync(), name);
      expect(file(source, 'review.md').readAsStringSync(), 'review.md');
    },
  );

  test('bad names, hashes, duplicate and empty selections leave no staging directory', () async {
    for (final value in [
      '../outside.md',
      r'away\file.md',
      '/outside.md',
      'note.js',
      'two//levels.md',
    ]) {
      row['name'] = value;
      await expectLater(stageEvidence(source, plan, dir('bad')), rejected);
    }
    row['name'] = name;
    for (final list in [
      [],
      [row, row],
      [
        {...row, 'sha256': 'bad'},
      ],
      [
        {...row, 'finished': 3},
      ],
    ]) {
      plan['entries'] = list;
      await expectLater(stageEvidence(source, plan, dir('bad')), rejected);
    }
    expect(root.listSync(), hasLength(1));
  });

  test(
    'nested mismatch rolls back all copies and leaves source unchanged',
    () async {
      final folder = Directory(p.join(source.path, 'archive'))..createSync();
      file(folder, 'plan.json').writeAsStringSync('changed');
      plan['entries'] = [
        row,
        {...row, 'name': 'archive/plan.json'},
      ];
      await expectLater(stageEvidence(source, plan, dir('bad')), rejected);
      expect(root.listSync(), hasLength(1));
      expect(file(folder, 'plan.json').readAsStringSync(), 'changed');
      file(folder, 'plan.json').writeAsStringSync(name);
      await stageEvidence(source, plan, dir('out'));
      expect(
        File(p.join(dir('out').path, 'data', 'archive', 'plan.json'))
            .readAsStringSync(),
        name,
      );
    },
  );

  test('destination must be new and outside source', () async {
    final existing = dir('busy')..createSync();
    file(existing, 'keep').writeAsStringSync('keep');
    for (final dest in [
      existing,
      source,
      Directory(p.join(source.path, 'child')),
    ]) {
      await expectLater(stageEvidence(source, plan, dest), rejected);
    }
    expect(file(existing, 'keep').readAsStringSync(), 'keep');
  });

  test(
    'links invalidate a cache and cannot redirect a copy or destination',
    () async {
      final cache = dir('cache')..createSync();
      Link(p.join(cache.path, name)).createSync(file(source, name).path);
      final result = await stageEvidence(
        source,
        plan,
        dir('safe'),
        cache: cache,
      );
      expect(result['cacheHit'], isFalse);
      final dest = dir('dangling');
      Link(dest.path).createSync(dir('missing').path);
      await expectLater(stageEvidence(source, plan, dest), rejected);
      Link(p.join(source.path, 'redirect')).createSync(cache.path);
      file(cache, 'data.txt').writeAsStringSync(name);
      row['name'] = 'redirect/data.txt';
      await expectLater(stageEvidence(source, plan, dir('bad')), rejected);
      expect(dir('bad').existsSync(), isFalse);
    },
    skip: Platform.isWindows
        ? 'Creating symlinks requires a Windows privilege'
        : false,
  );
}
