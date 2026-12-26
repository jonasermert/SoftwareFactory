import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  final root = Directory('../..'), commit = 'a' * 40;
  late Directory temp;
  late File output;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('trial verify ');
    output = File('${temp.path}/candidate.zip');
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });

  String pack({
    bool legacy = false,
    String? extra,
    bool tamper = false,
    bool invalidate = false,
    bool duplicate = false,
    bool badInput = false,
    bool badLegacy = false,
  }) {
    final archive = Archive();
    final digest = sha256.convert([65]).toString();
    final files = <String, String>{
      for (final name in [
        'field_notes/lib/app.dart',
        'field_notes/lib/features/archive/page.dart',
        'field_notes/test/storage_test.dart',
        'field_notes/test/archive_route_test.dart',
        'field_notes/pubspec.yaml',
        'field_notes/pubspec.lock',
        'common/lib/common.dart',
        'common/pubspec.yaml',
        for (final client in ['orders', 'receipts'])
          for (final file in ['main.dart', 'pubspec.yaml', 'pubspec.lock'])
            '$client/$file',
        if (extra != null) extra,
      ])
        name: digest,
    };
    for (final name in files.keys) {
      archive.addFile(ArchiveFile.bytes(name, [tamper ? 66 : 65]));
    }
    List steps(List<String> names) => [
      for (final step in names)
        {'step': step, 'code': invalidate ? 1 : 0, 'outputSha256': digest},
    ];
    final inputs = rehearsalInputs(root, legacy: legacy);
    if (badLegacy) inputs['scripts/rehearsal.py'] = digest;
    if (badInput) inputs['config/reference-projects.json'] = digest;
    final report = jsonEncode({
      'schema': 'factory.trial.v1',
      'commit': commit,
      'inputs': inputs,
      'files': files,
      'desktop': {'fresh': true, 'sessionInvalidated': true, 'restored': 2},
      'browser': {'freshContexts': 2},
      'runner': {'leased': 'waiting', 'remote': 'interrupted'},
      'sdk': {
        'steps': steps([
          '--version',
          'create',
          'pub',
          'test',
          'format',
          'analyze',
          'test',
        ]),
        'migration': {
          'versions': ['1.0.0', '2.0.0'],
          'consumers': {
            for (final client in ['orders', 'receipts'])
              client: steps([
                'pub',
                'analyze',
                'main.dart',
                'pub',
                'analyze',
                'main.dart',
              ]),
          },
        },
      },
    });
    archive.addFile(
      ArchiveFile.bytes(
        'report.json',
        utf8.encode(
          duplicate ? report.replaceFirst('{', '{"commit":"$commit",') : report,
        ),
      ),
    );
    final bytes = ZipEncoder().encode(archive);
    output.writeAsBytesSync(bytes);
    return sha256.convert(bytes).toString();
  }

  test(
    'Dart and archived v1 tool manifests are verified against trusted inputs',
    () {
      for (final legacy in [true, false]) {
        final hash = pack(legacy: legacy);
        expect(verifyRehearsal(root, output, hash, commit)['commit'], commit);
        expect(
          () => verifyRehearsal(root, output, 'b' * 64, commit),
          throwsA(isA<Denied>()),
        );
        expect(
          () => verifyRehearsal(root, output, hash, 'c' * 40),
          throwsA(isA<Denied>()),
        );
      }
    },
  );
  test('reject altered members, path escape, incorrect tools, failed steps and duplicate keys', () {
    for (final generate in [
      () => pack(tamper: true),
      () => pack(extra: 'field_notes/lib/../../other.dart'),
      () => pack(badInput: true),
      () => pack(legacy: true, badLegacy: true),
      () => pack(invalidate: true),
    ]) {
      final hash = generate();
      expect(
        () => verifyRehearsal(root, output, hash, commit),
        throwsA(isA<Denied>()),
      );
    }
    final hash = pack(duplicate: true);
    expect(
      () => verifyRehearsal(root, output, hash, commit),
      throwsFormatException,
    );
  });
  test('archived tools use local checkout line endings and reject unexpected replacements', () {
    const retired = 'scripts/rehearsal.py';
    for (final input in [
      'config/rehearsal.lock.json',
      'config/reference-projects.json',
      'scripts/extensions/starter_storage.py',
      'scripts/feature_kit.py',
      'scripts/scheduling.py',
    ]) {
      final file = File('${temp.path}/$input');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        File('${root.path}/$input')
            .readAsStringSync()
            .replaceAll('\r\n', '\n')
            .replaceAll('\n', '\r\n'),
      );
    }
    expect(
      rehearsalInputs(temp, legacy: true)[retired],
      '24d95c4c33f2dd3e551622adb3e38bed6a52c9efa5cf3263f08716bb52775766',
    );
    File('${temp.path}/$retired').writeAsStringSync('changed');
    expect(() => rehearsalInputs(temp, legacy: true), throwsA(isA<Denied>()));
    expect(
      rehearsalInputs(root).keys,
      containsAll([
        'packages/factory_browser/lib/src/flutter_tasks.dart',
        'packages/factory_browser/lib/src/flutter_planning.dart',
        'packages/factory_browser/lib/src/flutter_exports.dart',
        'packages/factory_browser/lib/src/flutter_account.dart',
      ]),
    );
  });
  test('existing destination cannot start a probe or be replaced', () async {
    output.writeAsStringSync('kept');
    await expectLater(
      runRehearsal(
        root,
        temp,
        commit,
        output,
        browserProbe: () async => fail('browser launch'),
      ),
      throwsA(isA<Denied>()),
    );
    expect(output.readAsStringSync(), 'kept');
  });
}
