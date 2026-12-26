import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

class _Result implements Sink<Digest> {
  Digest? digest;
  @override
  void add(Digest value) => digest = value;
  @override
  void close() {}
}

/// Check the completed ZIP before making it available to an operator.
/// Reading the directory alone does not decode payloads. CRC verification
/// also cannot distinguish a valid replacement from the intended input.
Future<void> verifyBundleArchive(File zip, Map<String, Digest> expected) async {
  final input = InputFileStream(zip.path);
  try {
    final decoder = ZipDecoder();
    final archive = decoder.decodeStream(input, verify: true);
    if (expected.isEmpty ||
        decoder.directory.fileHeaders.length != expected.length ||
        archive.files.length != expected.length) {
      throw const FormatException('Incomplete or duplicate bundle entries');
    }
    for (final entry in archive) {
      final digest = expected[entry.name];
      if (digest == null || !entry.isFile || entry.isSymbolicLink) {
        throw const FormatException('Unexpected bundle entry');
      }
      final result = _Result();
      final output = SinkOutputStream(sha256.startChunkedConversion(result));
      try {
        entry.writeContent(output);
      } finally {
        output.closeSync();
      }
      if (output.length != entry.size || result.digest != digest) {
        throw FormatException('Incorrect bundle content for ${entry.name}');
      }
    }
  } on ArchiveException {
    throw const FormatException('Damaged bundle');
  } finally {
    await input.close();
  }
}
