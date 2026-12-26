import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const name = 'path-1.9.1.tar.gz';
  test('offline mode refuses absent, oversized and substituted inputs without replacing them', () async {
    final folder = await Directory.systemTemp.createTemp('reference-check-');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/$name');
    await expectLater(
      mirrorReference(folder, offline: true),
      throwsA(isA<FileSystemException>()),
    );
    expect(file.existsSync(), isFalse);
    for (final bytes in [
      [0, 1, 2],
      List<int>.filled(1048577, 0),
    ]) {
      await file.writeAsBytes(bytes);
      await expectLater(
        mirrorReference(folder, offline: true),
        throwsFormatException,
      );
      expect(file.readAsBytesSync(), orderedEquals(bytes));
    }
  });
  final mirror = Platform.environment['FACTORY_REFERENCE_MIRROR'];
  test('verify the published archive twice and reject a one-byte mutation on a copy', () async {
    final source = Directory(mirror!);
    await mirrorReference(source, offline: true);
    final folder = await Directory.systemTemp.createTemp('mirror-copy-');
    addTearDown(() => folder.delete(recursive: true));
    final copy = await File('${source.path}/$name')
        .copy('${folder.path}/$name');
    await mirrorReference(folder, offline: true);
    final bytes = copy.readAsBytesSync();
    bytes.last ^= 1;
    await copy.writeAsBytes(bytes);
    await expectLater(
      mirrorReference(folder, offline: false),
      throwsFormatException,
    );
    expect(copy.readAsBytesSync(), orderedEquals(bytes));
    await mirrorReference(source, offline: true);
  }, skip: mirror == null);
}
