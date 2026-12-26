import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory folder;
  final head = 'a' * 40;
  const version = '2.0.0-rc.2';
  late File binary, sums, web;
  File file(String name) => File(p.join(folder.path, name));
  void rehash() {
    sums.writeAsStringSync(
      [
        for (final f in folder.listSync().whereType<File>())
          if (f.path != sums.path)
            '${sha256.convert(f.readAsBytesSync())}  ${p.basename(f.path)}',
      ].join('\n'),
    );
  }

  void write({String? missing, ArchiveFile? extra}) {
    final archive = Archive();
    for (final name in requiredWebFiles) {
      if (name != missing)
        archive.addFile(
          ArchiveFile.string(name, 'synthetic data for $name')
            ..compression = name == 'index.html' ? CompressionType.none : null,
        );
    }
    if (extra != null) archive.addFile(extra);
    web.writeAsBytesSync(ZipEncoder().encodeBytes(archive));
    rehash();
  }

  Future<RowData> verify() => inspectBundle(folder, head, version);
  setUp(() {
    folder = Directory.systemTemp.createTempSync('release-bundle-');
    addTearDown(() => folder.delete(recursive: true));
    binary = file('factory-linux-x86_64')..writeAsStringSync('never execute');
    web = file('dashboard-$version.zip');
    sums = file('SHA256SUMS');
    file('manifest.json').writeAsStringSync(
      jsonEncode({
        'head': head,
        'version': version,
        'binary': p.basename(binary.path),
        'status': 'candidate',
      }),
    );
    file('RELEASE.md').writeAsStringSync('Draft');
    write();
  });
  test(
    'pending until all evidence including the current pilot matches',
    () async {
      final result = await verify();
      final (initial, record) = await releaseAcceptance(
        result,
        null,
        () async => null,
      );
      expect(initial['pending'], releaseChecks);
      expect(initial['readyForReview'], isFalse);
      for (final value in record['checks'].values) {
        value['status'] = 'passed';
        value['evidence'] = 'observed';
      }
      for (final bad in [null, 'other']) {
        await expectLater(
          releaseAcceptance(result, record, () async => bad),
          throwsFormatException,
        );
      }
      expect(
        (await releaseAcceptance(
          result,
          record,
          () async => 'observed',
        )).$1['readyForReview'],
        isTrue,
      );
      record['checks']['browser']['status'] = 'failed';
      expect(
        (await releaseAcceptance(
          result,
          record,
          () async => 'observed',
        )).$1['failed'],
        ['browser'],
      );
    },
  );
  test('reject stale evidence and empty acceptance comments', () async {
    final result = await verify();
    final (_, record) = await releaseAcceptance(result, null, () async => null);
    for (final key in ['bundle', 'head', 'version']) {
      await expectLater(
        releaseAcceptance(result, {...record, key: 'wrong'}, () async => null),
        throwsFormatException,
      );
    }
    record['checks']['warp']['status'] = 'passed';
    await expectLater(
      releaseAcceptance(result, record, () async => null),
      throwsFormatException,
    );
  });
  test(
    'wrong commit, changed binary, duplicate checksum and unexpected files',
    () async {
      await expectLater(
        inspectBundle(folder, 'b' * 40, version),
        throwsFormatException,
      );
      binary.writeAsStringSync('changed');
      await expectLater(verify(), throwsFormatException);
      rehash();
      sums.writeAsStringSync(
        '\n${sums.readAsLinesSync().first}',
        mode: FileMode.append,
      );
      await expectLater(verify(), throwsFormatException);
      rehash();
      file('extra').createSync();
      await expectLater(verify(), throwsFormatException);
    },
  );
  test(
    'reject path traversal, missing files, archive links and corrupt contents',
    () async {
      write(missing: 'Status.js');
      await expectLater(verify(), throwsFormatException);
      for (final extra in [
        ArchiveFile.string('../escape', 'unsafe'),
        ArchiveFile.symlink('link', 'index.html'),
      ]) {
        write(extra: extra);
        await expectLater(verify(), throwsFormatException);
      }
      write();
      final bytes = web.readAsBytesSync();
      final offset =
          30 + bytes[26] + 256 * bytes[27] + bytes[28] + 256 * bytes[29];
      expect(bytes[offset], 's'.codeUnitAt(0));
      bytes[offset] ^= 1;
      web.writeAsBytesSync(bytes);
      rehash();
      await expectLater(verify(), throwsA(isA<ArchiveChecksumException>()));
    },
  );
  test(
    'regular file set cannot contain a linked binary',
    () async {
      final dest = binary.renameSync(file('external').path);
      Link(binary.path).createSync(dest.path);
      await expectLater(verify(), throwsFormatException);
    },
    skip: Platform.isWindows
        ? 'requires permission to create symbolic links'
        : false,
  );
}
