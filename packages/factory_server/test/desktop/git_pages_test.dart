import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory(
      Directory.systemTemp.createTempSync('pages-').resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.deleteSync(recursive: true));
  });
  String git(List<String> args) {
    final result = Process.runSync('git', [
      '-c',
      'user.name=Test',
      '-c',
      'user.email=t@example.invalid',
      ...args,
    ], workingDirectory: root.path);
    expect(result.exitCode, 0, reason: result.stderr);
    return (result.stdout as String).trim();
  }

  test('pin history across a new commit and strip messages', () async {
    git(['init', '-q']);
    for (var i = 0; i < 7; i++) {
      git(['commit', '--allow-empty', '-qm', 'private']);
    }
    final expected = const LineSplitter().convert(git(['rev-list', 'HEAD']));
    var result = await commitPage(root, limit: 2);
    git(['commit', '--allow-empty', '-qm', 'new']);
    final rows = <String>[];
    while (true) {
      expect(result['head'], expected.first);
      expect(result['commits'].length, lessThanOrEqualTo(2));
      expect(jsonEncode(result), isNot(contains('private')));
      for (final row in result['commits']) {
        expect(row['timestamp'], isA<int>());
        rows.add(row['commit']);
        expect(row['parents'], expected.skip(rows.length).take(1));
      }
      if (result['next'] == null) break;
      result = await commitPage(root, limit: 2, cursor: result['next']);
    }
    expect(rows, expected);
    expect((await commitPage(root, limit: 8))['next'], isNull);
    expect(
      (await commitPage(root, cursor: '${expected.first}:7'))['commits'],
      isEmpty,
    );
  });
  test('invalid cursor or page bounds before invoking Git', () async {
    for (final limit in [0, -1, 201]) {
      await expectLater(commitPage(root, limit: limit), throwsA(isA<Denied>()));
    }
    for (final cursor in [
      '--all',
      'HEAD:1',
      '${"f" * 40}:-1',
      '${"a" * 40}:1000000000',
    ]) {
      await expectLater(
        commitPage(root, cursor: cursor),
        throwsA(isA<Denied>()),
      );
    }
  });
  test(
    'GitHub export accepts BOM and rejects duplicate keys or oversized input',
    () {
      final file = File(p.join(root.path, 'issues.json'));
      file.writeAsStringSync('\ufeff[{"number":1,"state":"CLOSED"}]');
      expect(phaseQueueExport(file)['matched'], 0);
      file.writeAsStringSync('[{"number":1,"number":2,"state":"CLOSED"}]');
      expect(() => phaseQueueExport(file), throwsFormatException);
      file.writeAsStringSync('[]${" " * (8 * 1024 * 1024)}');
      expect(() => phaseQueueExport(file), throwsA(isA<Denied>()));
    },
  );
}
