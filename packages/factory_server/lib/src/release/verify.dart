part of '../../factory_server.dart';

const releaseChecks = ['browser', 'macos', 'raspberry-pi', 'warp', 'campaign'];
const requiredWebFiles = {
  'index.html',
  'factory.js',
  'Dashboard.js',
  'Status.js',
  'shared.js',
  'assets/index.css',
  'factory.svg',
  'version.json',
  'NOTICES.md',
  'fonts/Geist.ttf',
  'fonts/GeistMono.ttf',
  'fonts/OFL.txt',
};

void _verify(bool ok, String message) {
  if (!ok) throw FormatException(message);
}

class _Discard implements Sink<List<int>> {
  @override
  void add(List<int> data) {}
  @override
  void close() {}
}

void _verifyZip(
  File file, {
  required bool dashboardWeb,
  required String head,
  required String version,
}) {
  final assets = <String, String>{};
  final metadata = BytesBuilder();
  final input = zip.InputFileStream(file.path);
  try {
    final entries = zip.ZipDirectory();
    final names = <String>{}, nonempty = <String>{};
    var remaining = 512 * 1024 * 1024;
    for (final header in entries.headers(input, verify: true)) {
      final name = header.filename;
      _verify(
        names.add(name) &&
            name.isNotEmpty &&
            !name.contains('\x00') &&
            !name.contains(r'\') &&
            !p.posix.isAbsolute(name) &&
            !p.windows.isAbsolute(name) &&
            !name.split('/').contains('..') &&
            (header.externalFileAttributes >> 16) & 0xf000 != 0xa000 &&
            header.uncompressedSize >= 0 &&
            header.uncompressedSize <= remaining &&
            header.generalPurposeBitFlag & 1 == 0,
        'Invalid web archive structure',
      );
      remaining -= header.uncompressedSize;
      final member = header.file;
      _verify(
        member != null &&
            member.filename == name &&
            member.uncompressedSize == header.uncompressedSize,
        'Invalid local header',
      );
      // Streaming decompression checks the declared length and CRC without
      // writing files or retaining the entire uncompressed archive.
      final stamp = dashboardWeb && name == 'version.json';
      if (dashboardWeb) {
        _verify(
          stamp
              ? header.uncompressedSize <= 1024 * 1024
              : validWebAsset(name) && !name.endsWith('.map'),
          'Invalid Flutter asset',
        );
      }
      final digest = _FileDigest();
      final hash = sha256.startChunkedConversion(digest);
      final sink = zip.SinkOutputStream(dashboardWeb ? hash : _Discard());
      if (stamp)
        sink.watch = (chunk) {
          _verify(
            metadata.length + chunk.length <= 1024 * 1024,
            'Oversized Flutter metadata',
          );
          metadata.add(chunk);
        };
      member!
        ..verify = true
        ..throwOnError = true
        ..decompress(sink);
      sink.flush();
      if (dashboardWeb) {
        hash.close();
        if (!stamp) assets[name] = digest.value.toString();
      }
      _verify(
        sink.length == header.uncompressedSize,
        'Web Archive incomplete or damaged',
      );
      if (sink.length > 0) nonempty.add(name);
    }
    _verify(
      entries.filePosition >= 0 &&
          names.length == entries.totalCentralDirectoryEntries &&
          nonempty.containsAll(
            dashboardWeb
                ? {...requiredDashboardAssets, 'version.json'}
                : requiredWebFiles,
          ),
      'Web Archive incomplete or damaged',
    );
    if (dashboardWeb) {
      final info = decodeUniqueJson(utf8.decode(metadata.takeBytes()));
      _verify(
        info is RowData &&
            info['commit'] == head &&
            info['package_name'] == 'factory_dashboard' &&
            info['version'] == version &&
            const DeepCollectionEquality().equals(info['hashes'], assets),
        'Dashboard build does not match the candidate',
      );
    }
  } finally {
    input.closeSync();
  }
}

Future<RowData> inspectBundle(
  Directory folder,
  String head,
  String version,
) async {
  _verify(
    folder.existsSync() && !FileSystemEntity.isLinkSync(folder.path),
    'Package folder missing',
  );
  final files = <String>{};
  for (final entry in folder.listSync(followLinks: false)) {
    _verify(
      entry is File &&
          FileSystemEntity.typeSync(entry.path, followLinks: false) ==
              FileSystemEntityType.file,
      'Only regular files allowed in the package',
    );
    files.add(p.basename(entry.path));
  }
  File file(String name) => File(p.join(folder.path, name));
  final manifest = decodeUniqueJson(file('manifest.json').readAsStringSync());
  _verify(
    manifest is RowData &&
        manifest['status'] == 'candidate' &&
        manifest['version'] == version &&
        manifest['head'] == head,
    'Version, commit or candidate status is not correct',
  );
  final binary = manifest['binary'];
  _verify(
    binary is String &&
        RegExp(r'^factory-[a-z0-9]+-[A-Za-z0-9_]+$').hasMatch(binary),
    'Invalid CLI filename',
  );
  final archive = 'dashboard-$version.zip';
  final required = <String>{binary, archive, 'manifest.json', 'RELEASE.md'};
  _verify(
    const SetEquality<String>().equals(files, {...required, 'SHA256SUMS'}),
    'Unexpected or missing package files',
  );
  final hashes = <String, String>{};
  final sums = file('SHA256SUMS').readAsBytesSync();
  for (final line in const LineSplitter().convert(utf8.decode(sums))) {
    final match = RegExp(r'^([0-9a-f]{64})  (.+)$').firstMatch(line);
    _verify(
      match != null &&
          required.contains(match[2]) &&
          !hashes.containsKey(match[2]),
      'Invalid or double checksum line',
    );
    hashes[match![2]!] = match[1]!;
  }
  _verify(hashes.length == required.length, 'Incomplete checksums');
  for (final name in required.sorted()) {
    final path = file(name);
    _verify(
      path.lengthSync() > 0 &&
          !FileSystemEntity.isLinkSync(path.path) &&
          (await sha256.bind(path.openRead()).first).toString() == hashes[name],
      'File verification failed: $name',
    );
  }
  final dashboardWeb = manifest['schema'] == 'factory.candidate.v2';
  _verify(
    !manifest.containsKey('schema') || dashboardWeb,
    'Unsupported candidate schema',
  );
  _verifyZip(
    file(archive),
    dashboardWeb: dashboardWeb,
    head: head,
    version: version,
  );
  return {
    'head': head,
    'version': version,
    'bundle': sha256.convert(sums).toString(),
    'integrity': 'passed',
  };
}

Future<(RowData, RowData)> releaseAcceptance(
  RowData checked,
  Object? evidence,
  Future<String?> Function() proof,
) async {
  final identity = _projectFields(checked, ['head', 'version', 'bundle']);
  final record =
      evidence ??
      {
        ...identity,
        'checks': {
          for (final key in releaseChecks)
            key: {'status': 'pending', 'evidence': ''},
        },
      };
  if (record is! RowData ||
      identity.entries.any((e) => record[e.key] != e.value))
    throw const FormatException('Acceptance belongs to another package');
  final checks = record['checks'];
  _verify(
    checks is Map &&
        const SetEquality().equals(checks.keys.toSet(), releaseChecks.toSet()),
    'Invalid acceptance list',
  );
  final pending = <String>[], failed = <String>[];
  for (final key in releaseChecks) {
    final check = checks[key];
    _verify(
      check is Map && ['pending', 'passed', 'failed'].contains(check['status']),
      'Invalid status for $key',
    );
    _verify(
      check['evidence'] is String &&
          (check['status'] == 'pending' || check['evidence'].trim().isNotEmpty),
      'Lack of evidence for $key',
    );
    if (check['status'] == 'pending') pending.add(key);
    if (check['status'] == 'failed') failed.add(key);
  }
  if (checks['campaign']['status'] == 'passed') {
    final expected = await proof();
    _verify(
      expected != null &&
          expected.isNotEmpty &&
          expected == checks['campaign']['evidence'],
      'Current, complete pilot proof missing',
    );
  }
  return (
    {
      ...checked,
      'pending': pending,
      'failed': failed,
      'readyForReview': pending.isEmpty && failed.isEmpty,
    },
    record,
  );
}

Future<int> verifyRelease(
  Directory root,
  Directory state,
  List<String> args,
) async {
  final parser = ArgParser()
    ..addOption('template')
    ..addOption('evidence')
    ..addFlag('require-ready', negatable: false);
  final options = parser.parse(args);
  if (options.rest.length != 1 ||
      options['template'] != null && options['evidence'] != null)
    throw ArgParserException(
      'Specify one package and at most one acceptance file.',
    );
  final folder = Directory(options.rest.single);
  final version = File(p.join(root.path, 'VERSION')).readAsStringSync().trim();
  final head = await checkoutGit(root, ['rev-parse', 'HEAD']);
  final checked = await inspectBundle(folder, head, version);
  final evidence = options['evidence'] == null
      ? null
      : jsonDecode(File(options['evidence']).readAsStringSync());
  final (result, record) = await releaseAcceptance(checked, evidence, () async {
    if (!File(p.join(state.path, 'board.sqlite3')).existsSync()) return null;
    final app = await Dashboard.open(root, state);
    try {
      return await Pilot(app).releaseProof(
        File(p.join(root.path, 'campaigns', 'regression-pilot.yaml')),
      );
    } finally {
      await app.close();
    }
  });
  const encoder = JsonEncoder.withIndent('  ');
  if (options['template'] != null) {
    final target = File(options['template']).absolute;
    final dest = p.join(
      target.parent.resolveSymbolicLinksSync(),
      p.basename(target.path),
    );
    _verify(
      !p.isWithin(folder.resolveSymbolicLinksSync(), dest),
      'Save acceptance outside the package',
    );
    File(dest)
      ..createSync(exclusive: true)
      ..writeAsStringSync('${encoder.convert(record)}\n');
  }
  stdout.writeln(encoder.convert(result));
  return options['require-ready'] && result['readyForReview'] != true ? 2 : 0;
}
