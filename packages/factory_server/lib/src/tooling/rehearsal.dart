part of '../../factory_server.dart';

const _trialConfig = [
  'config/rehearsal.lock.json',
  'config/reference-projects.json',
];
// The v1 verifier still checks the exact tools after their retirement, those
// from 579bddb and the last Python modules it used. Choose the checkout's line endings from the local lock file.
// Keep checking all live inputs against the local filesystem.
const _retiredTrialTools = {
  'scripts/rehearsal.py': (
    'f20a690e737a7ca660bf90249afbde576336f890ecb1a85cc46ae111b00ddc3a',
    '24d95c4c33f2dd3e551622adb3e38bed6a52c9efa5cf3263f08716bb52775766',
  ),
  'scripts/rehearsal_flutter.py': (
    '1f11752a03706a2f0dcf4297a07addf14d5ef33b3ade3b617dda0c4de40022c4',
    '410c2bfdf211a8fa389444b8d590f9f1679ff88262ea4ff115aaa013e1580f98',
  ),
  'scripts/rehearsal_profiles.py': (
    'd453cc5576101aab84751cf93d75c012f7b03dc1d04b5f443cbc0419e570555f',
    'f310b0ddf52cc0809fef29d13b7e92b536d35aeccf94d51e928078e61a19527a',
  ),
  'packages/factory_browser/bin/legacy_profile.dart': (
    '9cb28e4732b738c220ac759d4d80014e5057ce0a1aefd5cfc8df31f5a5fcaa52',
    '99dc503c8e90e1b8176dfd1f8b3df3a0b2364baab14ffab0fd5f1f120b084e45',
  ),
  'scripts/extensions/starter_storage.py': (
    '5259be63a966f493136150becdac03453bb51e97d606cff17d9d3817d2abb9d0',
    '13a943547ed55b54091867b3dd5c8d9f0b44ae87115ed2a2a04ee765d6b2394c',
  ),
  'scripts/feature_kit.py': (
    'c759938e5b1a0925fd7bae479ee28ee8b660a40181cae9d6a0ecc41b4a8250ba',
    '7fa638e058d09f2b8ebd8333a5f49ea4d1c35f982dc9bb7ccc354a0eb224c445',
  ),
  'scripts/scheduling.py': (
    '7c067591fd749e9baee1c65400aad6b9efb2c86cf842e972f093d31a76982468',
    '33020da33e790d9fd890d2423637bcddbfed524b1a4e15fa5808e09436b4b97c',
  ),
};
const _dartTools = [
  'packages/factory_server/lib/src/tooling/rehearsal.dart',
  'packages/factory_server/lib/src/tooling/rehearsal_sdk.dart',
  'packages/factory_server/lib/src/desktop/first_run.dart',
  'packages/factory_server/lib/src/desktop/desktop_session.dart',
  'packages/factory_server/lib/src/flutter/starter_build.dart',
  'packages/factory_server/lib/src/flutter/starter_notes.dart',
  'packages/factory_server/lib/src/flutter/feature_kit.dart',
  'extensions/factory_reports/lib/src/analysis/feature_files.dart',
  'packages/factory_server/lib/src/automation/nodes.dart',
  'packages/factory_server/lib/src/operations/lab_runner.dart',
  'packages/factory_browser/bin/rehearsal.dart',
  'packages/factory_browser/lib/fresh_profile.dart',
  'packages/factory_browser/lib/editor.dart',
  'packages/factory_browser/lib/src/flutter_tasks.dart',
  'packages/factory_browser/lib/src/flutter_planning.dart',
  'packages/factory_browser/lib/src/flutter_exports.dart',
  'packages/factory_browser/lib/src/flutter_account.dart',
  'pubspec.lock',
];

const _requiredSources = {
  'field_notes/lib/app.dart',
  'field_notes/lib/features/archive/page.dart',
  'field_notes/test/storage_test.dart',
  'field_notes/test/archive_route_test.dart',
  'field_notes/pubspec.yaml',
  'field_notes/pubspec.lock',
  'common/lib/common.dart',
  'common/pubspec.yaml',
  'orders/main.dart',
  'orders/pubspec.yaml',
  'orders/pubspec.lock',
  'receipts/main.dart',
  'receipts/pubspec.yaml',
  'receipts/pubspec.lock',
};

Map<String, String> rehearsalInputs(Directory root, {bool legacy = false}) {
  final inputs = <String, String>{};
  final config = <RowData>[];
  var crlf = false;
  for (final path in [..._trialConfig, if (!legacy) ..._dartTools]) {
    final file = File(p.join(root.path, path));
    final bytes = _deliveryInput(file, 4000000);
    if (path == _trialConfig.first) crlf = utf8.decode(bytes).contains('\r\n');
    inputs[path] = sha256.convert(bytes).toString();
    if (_trialConfig.contains(path))
      config.add(decodeUniqueJson(utf8.decode(bytes)) as RowData);
  }
  if (legacy) {
    for (final entry in _retiredTrialTools.entries) {
      final digest = crlf ? entry.value.$2 : entry.value.$1;
      final file = File(p.join(root.path, entry.key));
      if (_featureType(file.path) != FileSystemEntityType.notFound) {
        _allowed(
          sha256.convert(_deliveryInput(file, 4000000)).toString() == digest,
          'Testing tools modified',
        );
      }
      inputs[entry.key] = digest;
    }
  }
  final lock = config[0], projects = config[1];
  _allowed(
    lock['schema'] == 'factory.reference-lock.v1' &&
        lock['archive']['sha256'] == _referenceDigest &&
        lock['repositories'].length == 3,
  );
  for (final (index, key) in ['app', 'windows', 'monorepo'].indexed) {
    final row = lock['repositories'][index];
    _allowed(
      row['commit'] == projects[key]['commit'] &&
          row['objects'] is RowData &&
          row['objects'].isNotEmpty,
    );
    _sha(row['commit']);
    for (final value in row['objects'].values) {
      _sha(value);
    }
  }
  return inputs;
}

void _validateRehearsal(RowData report, String commit) {
  _sha(commit);
  _allowed(
    report['schema'] == 'factory.trial.v1' && report['commit'] == commit,
  );
  final desktop = report['desktop'];
  const equal = DeepCollectionEquality();
  _allowed(
    desktop['fresh'] == true &&
        desktop['sessionInvalidated'] == true &&
        desktop['restored'] == 2 &&
        report['browser']['freshContexts'] == 2 &&
        equal.equals(report['runner'], {
          'leased': 'waiting',
          'remote': 'interrupted',
        }),
    'Incomplete recovery',
  );
  final sdk = report['sdk'], migration = sdk['migration'];
  _allowed(
    _keys(migration['consumers'], {'orders', 'receipts'}) &&
        equal.equals(migration['versions'], ['1.0.0', '2.0.0']),
  );
  void check(List steps, List<String> names) {
    _allowed(steps.length == names.length);
    for (final (i, step) in steps.indexed) {
      _allowed(
        step['step'] == names[i] &&
            step['code'] == 0 &&
            RegExp(r'^[a-f0-9]{64}$').hasMatch(step['outputSha256']),
      );
    }
  }

  check(sdk['steps'], [
    '--version',
    'create',
    'pub',
    'test',
    'format',
    'analyze',
    'test',
  ]);
  for (final history in migration['consumers'].values) {
    check(history, [
      'pub',
      'analyze',
      'main.dart',
      'pub',
      'analyze',
      'main.dart',
    ]);
  }
  _allowed(
    report['files'] is RowData &&
        _requiredSources.every((report['files'] as Map).containsKey),
  );
}

class _TrialSink implements Sink<List<int>> {
  _TrialSink(this.limit, this.collect);
  final int limit;
  final bool collect;
  final bytes = BytesBuilder();
  int length = 0;
  final result = _FileDigest();
  late final _hash = sha256.startChunkedConversion(result);
  @override
  void add(List<int> data) {
    length += data.length;
    _allowed(length <= limit);
    _hash.add(data);
    if (collect) bytes.add(data);
  }

  @override
  void close() => _hash.close();
}

RowData verifyRehearsal(
  Directory root,
  File file,
  String expected,
  String commit,
) {
  final raw = _deliveryInput(file, 16000000);
  _allowed(sha256.convert(raw).toString() == expected, 'Package digest');
  final entries = zip.ZipDirectory();
  var remaining = 32000000;
  final names = <String>{};
  final hashes = <String, String>{};
  RowData? report;
  for (final header in entries.headers(
    zip.InputMemoryStream(raw),
    verify: true,
  )) {
    final name = header.filename;
    final manifest = name == 'report.json';
    _allowed(
      names.add(name) &&
          (manifest ||
              _requiredSources.contains(name) ||
              RegExp(r'^field_notes/(lib|test)/[a-zA-Z0-9_/]+\.dart$')
                  .hasMatch(name)) &&
          !name.contains('//') &&
          (header.externalFileAttributes >> 16) & 0xf000 != 0xa000 &&
          header.uncompressedSize >= 0 &&
          header.uncompressedSize <= remaining &&
          header.generalPurposeBitFlag & 1 == 0,
    );
    remaining -= header.uncompressedSize;
    final member = header.file;
    _allowed(
      member != null &&
          member.filename == name &&
          member.uncompressedSize == header.uncompressedSize,
    );
    final sink = _TrialSink(header.uncompressedSize, manifest);
    final stream = zip.SinkOutputStream(sink);
    member!
      ..verify = true
      ..throwOnError = true
      ..decompress(stream);
    stream.flush();
    sink.close();
    _allowed(sink.length == header.uncompressedSize);
    if (manifest) {
      report = decodeUniqueJson(utf8.decode(sink.bytes.takeBytes())) as RowData;
    } else {
      hashes[name] = sink.result.value.toString();
    }
  }
  _allowed(
    report != null && entries.totalCentralDirectoryEntries == names.length,
  );
  _validateRehearsal(report!, commit);
  const equal = DeepCollectionEquality();
  _allowed(equal.equals(hashes, report['files']), 'File hash or inventory');
  final inputs = report['inputs'] as RowData;
  _allowed(
    equal.equals(
      inputs,
      rehearsalInputs(
        root,
        legacy: inputs.containsKey(_retiredTrialTools.keys.first),
      ),
    ),
    'Testing tools modified',
  );
  return report;
}

/// A candidate bundle carries test evidence only. Independent approval still
/// requires the digest and matching checkout and remains a separate operation.
Future<String> runRehearsal(
  Directory root,
  Directory sdk,
  String commit,
  File output, {
  required Future<RowData> Function() browserProbe,
  bool online = false,
}) async {
  _sha(commit);
  final target = File(
    p.join(
      output.absolute.parent.resolveSymbolicLinksSync(),
      p.basename(output.path),
    ),
  );
  _allowed(_featureType(target.path) == FileSystemEntityType.notFound);
  final inputs = rehearsalInputs(root);
  final temp = target.parent.createTempSync('.trial-');
  try {
    final folder = Directory(temp.resolveSymbolicLinksSync());
    final report = <String, dynamic>{
      'schema': 'factory.trial.v1',
      'commit': commit,
      'inputs': inputs,
      'started': _epoch().floor(),
      'python': null,
      'dart': Platform.version.split(' ').first,
      'desktop': await desktopRehearsal(
        root,
        Directory(p.join(folder.path, 'windows')),
      ),
      'browser': await browserProbe(),
      'runner': await runnerRehearsal(root),
      'sdk': await _sdkRehearsal(
        folder,
        Directory(sdk.resolveSymbolicLinksSync()),
        offline: !online,
      ),
      'finished': _epoch().floor(),
    };
    final files = <String, String>{};
    final paths = {
      ..._requiredSources,
      for (final file in _dartSources(
        Directory(p.join(folder.path, 'field_notes')),
      ))
        p.split(p.relative(file.path, from: folder.path)).join('/'),
    }.sorted();
    final archive = File(p.join(folder.path, 'bundle.zip'));
    final writer = zipio.ZipFileEncoder()..create(archive.path);
    try {
      for (final name in paths) {
        final file = File(p.join(folder.path, name));
        _allowed(_unlinked(file) && await _storageIdentity(file) != null);
        final data = _deliveryInput(file, 16000000);
        files[name] = sha256.convert(data).toString();
        writer.addArchiveFile(zip.ArchiveFile.bytes(name, data));
      }
      report['files'] = files;
      _validateRehearsal(report, commit);
      writer.addArchiveFile(
        zip.ArchiveFile.bytes(
          'report.json',
          utf8.encode(_prettyJSON.convert(report)),
        ),
      );
    } finally {
      writer.closeSync();
    }
    final digest = await _labHash(archive);
    verifyRehearsal(root, archive, digest, commit);
    _moveNew(archive, target);
    return digest;
  } finally {
    await temp.delete(recursive: true);
  }
}
