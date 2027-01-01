import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../../release/bundle_archive.dart';

void main() {
  late File zip;
  const name = 'pi-stack/softwarefactory/config/settings.yaml';
  const content = 'test deployment settings';
  final expected = {name: sha256.convert(utf8.encode(content))};

  setUp(() async {
    final folder = await Directory.systemTemp.createTemp('checked zip ');
    addTearDown(() => folder.delete(recursive: true));
    zip = File('${folder.path}/candidate.zip');
  });

  void write(List<ArchiveFile> entries, {bool corrupt = false}) {
    final output = OutputMemoryStream();
    final encoder = ZipEncoder()..startEncode(output);
    for (final entry in entries) {
      encoder.add(entry);
    }
    encoder.endEncode();
    final bytes = output.getBytes();
    if (corrupt) {
      final index = latin1.decode(bytes).indexOf(content);
      expect(index, greaterThan(0));
      bytes[index] ^= 1;
    }
    zip.writeAsBytesSync(bytes);
  }

  test(
    'stream large deflated and empty assets without extracting them',
    () async {
      final text = 'Überprüfung' * 180000;
      const second = 'pi-stack/.gitignore';
      write([
        ArchiveFile.string(name, text)..compression = CompressionType.deflate,
        ArchiveFile.string(second, ''),
      ]);
      await verifyBundleArchive(zip, {
        name: sha256.convert(utf8.encode(text)),
        second: sha256.convert([]),
      });
      expect(zip.parent.listSync().single.uri, zip.absolute.uri);
    },
  );

  test('reject a validly encoded replacement, even with its own CRC', () async {
    write([ArchiveFile.string(name, 'other deployment settings')]);
    await expectLater(
      verifyBundleArchive(zip, expected),
      throwsFormatException,
    );
  });

  test('reject corruption in a stored member', () async {
    write([
      ArchiveFile.string(name, content)..compression = CompressionType.none,
    ], corrupt: true);
    await expectLater(
      verifyBundleArchive(zip, expected),
      throwsFormatException,
    );
  });

  test('reject missing, extra, renamed and duplicate entries', () async {
    final original = ArchiveFile.string(name, content);
    final other = ArchiveFile.string('pi-stack/compose.yaml', content);
    for (final entries in [
      <ArchiveFile>[],
      [original, other],
      [other],
      [original, original],
    ]) {
      write(entries);
      await expectLater(
        verifyBundleArchive(zip, expected),
        throwsFormatException,
      );
    }
    write([original, original]);
    await expectLater(
      verifyBundleArchive(zip, {...expected, other.name: expected[name]!}),
      throwsFormatException,
    );
  });
}
