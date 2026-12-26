import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp, cache;
  final bytes = utf8.encode('test');
  final digest = sha256.convert(bytes).toString();
  final entry = {
    'url': 'https://packages.invalid/pkg.tar.gz',
    'sha256': digest,
  };
  const hosts = ['packages.invalid'];
  late File archive;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('cache-');
    addTearDown(() => temp.delete(recursive: true));
    cache = Directory(p.join(temp.path, 'cache'));
    archive = File(p.join(cache.path, digest));
  });
  test('no request on a miss without approval, invalid origin, credentials or path', () async {
    var calls = 0;
    Stream<List<int>> fetch(Uri url) async* {
      calls++;
      expect(url.toString(), entry['url']);
      yield bytes.sublist(0, 2);
      yield bytes.sublist(2);
    }

    await expectLater(
      cacheArchive(cache, entry, fetch: fetch),
      throwsA(isA<Denied>()),
    );
    for (final url in [
      'http://packages.invalid/a',
      'https://packages.invalid.other/file',
      'https://packages.invalid@other/a',
      'https://packages.invalid:8443/a',
      'https://packages.invalid:443/a',
      'https://packages.invalid/a/../x',
      'https://packages.invalid/a?token=x',
      'https://packages.invalid/a#x',
      'https://packages.invalid/%2e%2e/x',
    ]) {
      await expectLater(
        cacheArchive(cache, {...entry, 'url': url}, hosts: hosts, fetch: fetch),
        throwsA(isA<Denied>()),
      );
    }
    expect(calls, 0);
    expect(cache.existsSync(), isFalse);
    expect(await cacheArchive(cache, entry, hosts: hosts, fetch: fetch), {
      'sha256': digest,
      'source': 'download',
    });
    for (var i = 0; i < 2; i++) {
      expect(
        (await cacheArchive(cache, {'sha256': digest}, fetch: fetch))['source'],
        'cache',
      );
    }
    expect(calls, 1);
    archive.writeAsStringSync('corrupt');
    await expectLater(
      cacheArchive(cache, entry, hosts: hosts, fetch: fetch),
      throwsA(isA<Denied>()),
    );
    expect(archive.readAsStringSync(), 'corrupt');
    expect(calls, 1);
  });
  test('partial or oversized content never becomes visible', () async {
    for (final ArchiveFetch source in [
      (url) => Stream.value([1, 2]),
      (url) => const Stream.empty(),
      (url) => Stream.error(const SocketException('interrupted')),
      (url) => Stream.value(Uint8List(64 * 1024 * 1024 + 1)),
    ]) {
      await expectLater(
        cacheArchive(cache, entry, hosts: hosts, fetch: source),
        throwsA(anything),
      );
      expect(cache.listSync(), isEmpty);
    }
  });
  test('concurrent writer wins without replacement', () async {
    Stream<List<int>> collide(Uri url) async* {
      archive.writeAsStringSync('original');
      yield bytes;
    }

    await expectLater(
      cacheArchive(cache, entry, hosts: hosts, fetch: collide),
      throwsA(anything),
    );
    expect(archive.readAsStringSync(), 'original');
    expect(cache.listSync(), hasLength(1));
  });
  test(
    'reject directory and entry links, even if the linked digest is correct',
    () async {
      final folder = Directory(p.join(temp.path, 'elsewhere'))..createSync();
      final file = File(p.join(folder.path, digest))..writeAsBytesSync(bytes);
      final shortcut = Link(cache.path)..createSync(folder.path);
      await expectLater(cacheArchive(cache, entry), throwsA(isA<Denied>()));
      shortcut.deleteSync();
      cache.createSync();
      Link(archive.path).createSync(file.path);
      await expectLater(cacheArchive(cache, entry), throwsA(isA<Denied>()));
    },
    skip: Platform.isWindows ? 'Link creation may require privileges' : false,
  );
}
