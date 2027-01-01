import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'pi_config.dart';

const piBackupFiles = {
  '$boardVolume.tar.gz',
  '$automationVolume.tar.gz',
  '.env',
  'factory-token.txt',
  'state.json',
};
const _manifest = 'SHA256SUMS';
final _checksum = RegExp(r'^([0-9a-f]{64})  (.+)$');

Future<String> _backupHash(Directory folder, String name) async {
  final file = regular(p.join(folder.path, name));
  if (name.endsWith('.tar.gz')) {
    require(file.lengthSync() > 0, 'Leeres Sicherungsarchiv: $name');
  }
  return (await sha256.bind(file.openRead()).first).toString();
}

Future<void> sealPiBackup(Directory folder, Set<String> names) async {
  require(piBackupFiles.containsAll(names), 'Unerwartete Sicherungsdatei.');
  final lines = <String>[];
  for (final name in names.toList()..sort()) {
    final hash = await _backupHash(folder, name);
    permissions(p.join(folder.path, name), '600');
    lines.add('$hash  $name');
  }
  final manifest = File(p.join(folder.path, _manifest))
    ..createSync(exclusive: true);
  permissions(manifest.path, '600');
  await manifest.writeAsString('${lines.join('\n')}\n', flush: true);
  await _verifyBackup(folder, names);
}

/// Verify an operator's transferred copy without starting Docker.
Future<void> verifyPiBackup(Directory folder) async {
  final path = p.normalize(folder.absolute.path);
  require(!path.endsWith('.partial'), 'Unvollständige Sicherung.');
  await _verifyBackup(Directory(path));
}

Future<void> _verifyBackup(Directory folder, [Set<String>? expected]) async {
  require(
    FileSystemEntity.typeSync(folder.path, followLinks: false) ==
            FileSystemEntityType.directory &&
        folder.resolveSymbolicLinksSync() == folder.absolute.path,
    'Ungültiger Sicherungsordner.',
  );
  final manifest = regular(p.join(folder.path, _manifest));
  require(manifest.lengthSync() <= 1024, 'Ungültige Prüfsummenliste.');
  final hashes = <String, String>{};
  for (final line in await manifest.readAsLines()) {
    final match = _checksum.firstMatch(line);
    require(match != null, 'Ungültige Prüfsummenliste.');
    final name = match![2]!;
    require(
      piBackupFiles.contains(name) && !hashes.containsKey(name),
      'Ungültiger Name in der Prüfsummenliste.',
    );
    hashes[name] = match[1]!;
  }
  final listed = hashes.keys.toSet();
  final actual =
      folder
          .listSync(followLinks: false)
          .map((item) => p.basename(item.path))
          .toSet()
        ..remove(_manifest);
  require(
    listed.any((name) => name.endsWith('.tar.gz')) &&
        listed.length == actual.length &&
        listed.containsAll(actual) &&
        (expected == null ||
            listed.length == expected.length && listed.containsAll(expected)),
    'Unvollständige oder unerwartete Sicherungsdateien.',
  );
  for (final entry in hashes.entries) {
    require(
      await _backupHash(folder, entry.key) == entry.value,
      'Sicherungsdatei verändert: ${entry.key}',
    );
  }
}
