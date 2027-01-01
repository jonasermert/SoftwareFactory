import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:factory_server/factory_server.dart';

void main() {
  final fixtures = jsonDecode(
    File('test/fixtures/delivery.json').readAsStringSync(),
  );
  final commit = 'a' * 40;
  late Directory state;
  File file(String name) => File('${state.path}/$name');
  void select(String test) {
    final pair = fixtures['signed'][test], hex = pair[1] as String;
    file('manifest').writeAsStringSync(pair[0]);
    file('sig').writeAsBytesSync([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
  }

  Future<RowData> stage({String? sha}) => prepareDelivery(
    state,
    file('manifest'),
    file('sig'),
    file('keyring'),
    'qa',
    sha ?? commit,
    file('out.zip'),
  );
  setUp(() {
    state = Directory.systemTemp.createTempSync('handoff ');
    addTearDown(() => state.deleteSync(recursive: true));
    file('keyring').writeAsStringSync(jsonEncode(fixtures['trusted']));
    file('app.apk').writeAsStringSync('sample');
    select('valid');
  });
  test(
    'OpenSSL 3 signed delivery, exact bytes and exclusive publication',
    () async {
      final result = await stage();
      final bytes = file('out.zip').readAsBytesSync();
      expect(result, {
        'commit': commit,
        'count': 1,
        'sha256': sha256.convert(bytes).toString(),
      });
      final zip = ZipDecoder().decodeBytes(bytes, verify: true);
      expect(zip.files.map((f) => f.name), [
        'manifest.json',
        'manifest.sig',
        'test/de/app.apk',
      ]);
      expect(zip.files[0].content, file('manifest').readAsBytesSync());
      expect(zip.files[1].content, file('sig').readAsBytesSync());
      expect(zip.files.last.content, utf8.encode('sample'));
      await expectLater(stage(), throwsA(isA<Denied>()));
      expect(file('out.zip').readAsBytesSync(), bytes);
      final record = await toolDigest(file('out.zip').path, 'one', 'host');
      expect(record.last, result['sha256']);
    },
  );
  test('expired, collision, traversal, signer, checksum and signature changes leave no delivery', () async {
    file('signing.key').writeAsStringSync('sample');
    for (final name in (fixtures['signed'] as Map).keys.where(
      (k) => k != 'valid',
    )) {
      select(name);
      await expectLater(stage(), throwsA(isA<Denied>()), reason: name);
    }
    select('valid');
    await expectLater(stage(sha: 'b' * 40), throwsA(isA<Denied>()));
    file('app.apk').writeAsStringSync('changed');
    await expectLater(stage(), throwsA(isA<Denied>()));
    file('app.apk').writeAsStringSync('sample');
    file('manifest').writeAsStringSync(' ', mode: FileMode.append);
    await expectLater(stage(), throwsA(isA<Denied>()));
    expect(file('out.zip').existsSync(), isFalse);
    expect(state.listSync().whereType<Directory>(), isEmpty);
  });
  test('no replacement and no traversal of linked input', () async {
    file('app.apk').renameSync(file('real').path);
    Link(file('app.apk').path).createSync('real');
    await expectLater(stage(), throwsA(isA<Denied>()));
    expect(file('out.zip').existsSync(), isFalse);
  }, skip: Platform.isWindows);
  test('unsigned review exports retain only approved paths and preserve the signed delivery boundary', () async {
    final hash = sha256.convert(utf8.encode('sample')).toString();
    file('plan').writeAsStringSync(
      jsonEncode({
        'approved': {'app.apk': hash},
        'instructions': 'Prüfen',
        'expires': '2099-01-01',
      }),
    );
    Future<void> check(
      String kind,
      String target,
      String path,
      String manifest,
    ) async {
      final data = await stageDraft(kind, state, file('plan'), file(target));
      expect(data['count'], 1);
      final archive = ZipDecoder().decodeBytes(
        file(target).readAsBytesSync(),
        verify: true,
      );
      expect(
        archive.files.map((f) => f.name),
        unorderedEquals(['manifest.json', path]),
      );
      expect(utf8.decode(archive.findFile('manifest.json')!.content), manifest);
      expect(archive.findFile(path)!.content, utf8.encode('sample'));
    }

    await check(
      'bundle',
      'test.zip',
      'files/app.apk',
      '{"expires": "2099-01-01", "files": {"app.apk": "$hash"}, "instructions": "Pr\\u00fcfen"}',
    );
    file('plan').writeAsStringSync(
      jsonEncode([
        ['store', 'de', 'app.apk', hash, true],
        ['store', 'de', 'never.txt', hash, false],
      ]),
    );
    await check(
      'store',
      'store.zip',
      'store/de/app.apk',
      '{"store/de": {"app.apk": "$hash"}}',
    );
    file('plan').writeAsStringSync(
      jsonEncode([
        ['store', 'de', 'app.apk', '0' * 64, true],
      ]),
    );
    await expectLater(
      stageDraft('store', state, file('plan'), file('invalid.zip')),
      throwsA(isA<Denied>()),
    );
    expect(file('invalid.zip').existsSync(), isFalse);
  });
}
