import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import 'windows_resources.dart';

class _Discard implements Sink<List<int>> {
  const _Discard();
  @override
  void add(List<int> data) {}
  @override
  void close() {}
}

const _fonts = 'data/flutter_assets/packages/factory_dashboard/assets/fonts';
final _required = {
  'softwarefactory.exe',
  'flutter_windows.dll',
  'data/app.so',
  'data/icudtl.dat',
  'data/flutter_assets/fontmanifest.json',
  '$_fonts/geist.ttf',
  '$_fonts/geistmono.ttf',
  '$_fonts/ofl.txt',
  'engine/bin/factory_server.exe',
  for (final path in windowsEngineResources) 'engine/${path.toLowerCase()}',
  'engine/factory-commit.txt',
};

final _device = RegExp(r'^(con|prn|aux|nul|com[1-9¹²³]|lpt[1-9¹²³]) *(\.|$)');
final _invalid = RegExp(r'[<>:"|?*\x00-\x1f]|[. ]$');

/// Validate the actual ZIP from tar.exe, including explicit directory entries.
/// The same check applies before building the installer and after copying the
/// portable artifact into the private staging directory.
Future<void> verifyWindowsArchive(File file, String revision) async {
  final input = InputFileStream(file.path);
  try {
    final decoder = ZipDecoder();
    final archive = decoder.decodeStream(input, verify: true);
    // Archive replaces exact duplicate entries with the last one.
    if (archive.files.length != decoder.directory.fileHeaders.length) {
      throw StateError('Duplicate Windows archive entry');
    }
    final files = <String>{}, paths = <String>{}, directories = <String>{};
    for (final entry in archive.files) {
      if (entry.isSymbolicLink) throw StateError('Linked Windows entry');
      var name = entry.name.replaceAll('\\', '/').toLowerCase();
      if (entry.isDirectory && name == './') continue;
      if (name.startsWith('./')) name = name.substring(2);
      if (entry.isDirectory && name.endsWith('/')) {
        name = name.substring(0, name.length - 1);
      }
      final parts = name.split('/');
      if (!paths.add(name) ||
          parts.any(
            (part) =>
                part.isEmpty ||
                _invalid.hasMatch(part) ||
                _device.hasMatch(part),
          )) {
        throw StateError('Unexpected Windows archive entry');
      }
      for (var i = 1; i < parts.length; i++) {
        directories.add(parts.take(i).join('/'));
      }
      if (entry.isDirectory) {
        directories.add(name);
        continue;
      }
      if (name == 'engine/factoryengine.exe') {
        throw StateError('Mixed Windows engines');
      }
      if (parts.length >= 2 &&
          parts.first == 'engine' &&
          windowsResourceRoots.contains(parts[1]) &&
          !_required.contains(name)) {
        throw StateError('Unexpected packaged engine resource');
      }
      files.add(name);
      if (name == 'engine/factory-commit.txt') {
        // Unlabelled local builds have an empty marker. Staging requires
        // a clean, nonempty revision independently.
        if (entry.size > 64 || utf8.decode(entry.content).trim() != revision) {
          throw StateError('Wrong packaged commit');
        }
      } else if (entry.size == 0 &&
          (_required.contains(name) ||
              name.endsWith('.exe') ||
              name.endsWith('.dll'))) {
        throw StateError('Empty Windows component');
      }
    }
    if (files.any(directories.contains) || !files.containsAll(_required)) {
      throw StateError('Incomplete or conflicting Windows payload');
    }
    // ZIP verification is lazy. Reading the directory and revision alone
    // never checks the CRC or decoded length of the actual executables.
    // Stream each file without extracting it or keeping it in memory.
    final sink = SinkOutputStream(const _Discard());
    try {
      for (final entry in archive) {
        if (entry.isDirectory) continue;
        sink.reset();
        entry.writeContent(sink);
        sink.flush();
        if (sink.length != entry.size) {
          throw StateError('Incorrect Windows component length');
        }
      }
    } on ArchiveException {
      throw StateError('Damaged Windows archive component');
    } finally {
      sink.closeSync();
    }
  } finally {
    await input.close();
  }
}
