part of '../../factory_server.dart';

typedef PackageCheck = Future<int> Function(Directory, List<String>);

/// Only fixed commands from the replay, matrix and mutation operations.
class TrustedPackageChecks {
  TrustedPackageChecks(Directory sdk)
    : _sdk = _FlutterInstall.read('local=${sdk.absolute.path}');
  final _FlutterInstall _sdk;

  Future<int> run(Directory root, List<String> args) => _trialExec(
    _sdk.dart,
    [
      if (args.first == 'flutter') ...[_sdk.snapshot, '--suppress-analytics'],
      ...args.skip(1),
    ],
    root,
    900,
  );

  Future<String> trial(Directory copy) async {
    _allowed(
      await _trialExec(
            _sdk.dart,
            [_sdk.snapshot, '--suppress-analytics', 'pub', 'get', '--offline'],
            copy,
            300,
          ) ==
          0,
      'dependencies',
    );
    final stream = StreamController<List<int>>(sync: true);
    final events = MutationEvents();
    final drained = stream.stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach(events.add);
    int status;
    try {
      status = await _trialExec(
        _sdk.dart,
        [
          _sdk.snapshot,
          '--suppress-analytics',
          'test',
          '--machine',
          '--no-pub',
        ],
        copy,
        900,
        onBytes: (chunk, {required isError}) {
          if (!isError) stream.add(chunk);
        },
      );
    } finally {
      await stream.close();
      await drained;
    }
    return events.result(status);
  }
}

class MutationEvents {
  bool _completed = false, _failed = false, _ran = false;
  void add(String line) {
    dynamic event;
    try {
      event = jsonDecode(line);
    } on FormatException {
      return;
    }
    if (event is! RowData) return;
    if (event['type'] == 'done') _completed = true;
    if (event['type'] == 'testDone' &&
        event['hidden'] != true &&
        event['skipped'] != true) {
      _ran = true;
      _failed |= event['result'] == 'failure';
    }
  }

  String result(int code) {
    if (!_completed || !_ran) return 'unknown';
    if (_failed && code != 0) return 'failed';
    return !_failed && code == 0 ? 'passed' : 'unknown';
  }
}

Future<T> _trialCopy<T>(
  Directory root,
  String head,
  Future<T> Function(Directory) use,
) async {
  final temp = await Directory.systemTemp.createTemp('factory-check-');
  try {
    return await use(await _isolatedCopy(root, head, temp, 'source'));
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<RowData> mutationCheck(
  Directory root,
  String path,
  List<int> lines,
  Future<String> Function(Directory) trial,
) async {
  const replacements = {
    '==': '!=',
    '!=': '==',
    '>': '<=',
    '<': '>=',
    '>=': '<',
    '<=': '>',
  };
  final condition = RegExp(
    r'^(\s*if\s*\(\s*[\w.]+\s+)(==|!=|>=|<=|>|<)(\s+[\w.]+\s*\)\s*\{?\s*)$',
    unicode: true,
  );
  _allowed(
    RegExp(r'^lib/(?:[A-Za-z0-9_-]+/)*[\w-]+\.dart$').hasMatch(path) &&
        lines.isNotEmpty &&
        lines.length <= 20 &&
        lines.toSet().length == lines.length,
    'choose 1 to 20 unique source lines in lib/',
  );
  final head = await _inspectGit(root, ['rev-parse', 'HEAD']);
  File file(Directory dir) => File(p.joinAll([dir.path, ...path.split('/')]));
  final original = await _trialCopy(root, head, (copy) async {
    final content = _featureText(file(copy))
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    _allowed(await trial(copy) == 'passed', 'baseline must pass');
    return content;
  });
  final mutations = <RowData>[];
  for (final number in lines) {
    _allowed(number >= 1 && number <= original.length, 'invalid line');
    final match = condition.firstMatch(original[number - 1]);
    _allowed(match != null, 'unsupported condition');
    final op = match![2]!;
    final changed = [...original];
    changed[number - 1] = '${match[1]}${replacements[op]}${match[3]}';
    final outcome = await _trialCopy(root, head, (copy) async {
      final target = file(copy);
      _allowed(
        _featureType(target.path) == FileSystemEntityType.file &&
            _unlinked(target),
      );
      await target.writeAsString(changed.join('\n'));
      return trial(copy);
    });
    mutations.add({
      'line': number,
      'operator': op,
      'replacement': replacements[op],
      'result': switch (outcome) {
        'passed' => 'survived',
        'failed' => 'killed',
        _ => 'unknown',
      },
    });
  }
  return {'commit': head, 'source': path, 'mutations': mutations};
}

RowData selectRepeatedTests(RowData config, String head) {
  final RowData data = config['selection'];
  final project = config['project'];
  _allowed(
    data['commit'] == head &&
        project is String &&
        project.isNotEmpty &&
        data['project'] == project,
    'project or revision',
  );
  final int minimum = config['minimum'];
  _allowed(minimum >= 2 && minimum <= 20, 'minimum');
  final reasons = Set<String>.from(data['fullReasons']);
  final missed = data['missed'];
  if (data['forceNext'] as bool ||
      (missed is bool ? missed : (missed as List).isNotEmpty))
    reasons.add('regression-risk');
  final files = <String>{};
  for (final key in data['selected'] as List) {
    final String? path = config['paths'][key];
    if (path == null || path.isEmpty) {
      reasons.add('missing-file');
      continue;
    }
    _allowed(
      path.startsWith('test/') &&
          path.endsWith('_test.dart') &&
          !path.contains(RegExp(r'[\\:\x00]')) &&
          !path.split('/').any(['', '.', '..'].contains),
      'path',
    );
    files.add(path);
  }
  if (files.isEmpty) reasons.add('empty');
  return {
    'files': reasons.isEmpty ? files.sorted() : <String>[],
    'fullReasons': reasons.sorted(),
  };
}

Future<String?> _testLock(Directory copy) async {
  final file = File(p.join(copy.path, 'pubspec.lock'));
  if (_featureType(file.path) != FileSystemEntityType.file || !_unlinked(file))
    return null;
  return (await sha256.bind(file.openRead()).first).toString();
}

Future<RowData> repeatFlutter(
  Directory root,
  RowData config,
  PackageCheck run,
) async {
  final head = await _inspectGit(root, ['rev-parse', 'HEAD']);
  final choice = selectRepeatedTests(config, head);
  final int seed = config['seed'];
  _allowed(seed >= 0 && seed <= 2147483646, 'seed');
  final rows = <RowData>[];
  for (final value in [...List.filled(config['minimum'], seed), seed + 1]) {
    rows.add(
      await _trialCopy(root, head, (copy) async {
        _allowed(
          await run(copy, ['flutter', 'pub', 'get', '--offline']) == 0,
          'dependencies',
        );
        final digest = await _testLock(copy);
        _allowed(digest != null, 'lockfile');
        _allowed(rows.isEmpty || rows.first['lock'] == digest, 'lock drift');
        final files = List<String>.from(choice['files']);
        for (final path in files) {
          final file = File(p.joinAll([copy.path, ...path.split('/')]));
          _allowed(file.existsSync() && _unlinked(file), 'test file');
        }
        final code = await run(copy, [
          'flutter',
          'test',
          '--no-pub',
          '--test-randomize-ordering-seed=$value',
          ...files,
        ]);
        return <String, dynamic>{
          'seed': value,
          'exitCode': code,
          'lock': digest,
        };
      }),
    );
  }
  return {
    'commit': head,
    'project': config['project'],
    'selection': choice,
    'runs': rows,
    'passed': rows.every((r) => r['exitCode'] == 0),
  };
}

Future<RowData> monorepoChecks(
  Directory root,
  RowData packages,
  int workers,
  PackageCheck run,
) async {
  _allowed(
    packages.isNotEmpty &&
        packages.length <= 80 &&
        workers >= 1 &&
        workers <= 4,
    'worker count or package count',
  );
  final deps = {
    for (final e in packages.entries)
      e.key: List<String>.from(e.value['after']),
  };
  final plan = lab.packageWaves(deps, List.generate(workers, (i) => '$i'));
  final paths = <String>{};
  for (final e in packages.entries) {
    final String path = e.value['path'];
    final normalized = p.posix.normalize(path);
    _allowed(
      path.isNotEmpty &&
          !path.contains(RegExp(r'[\\:\x00]')) &&
          !path.startsWith('/') &&
          !path.split('/').contains('..') &&
          paths.add(
            Platform.isWindows ? normalized.toLowerCase() : normalized,
          ) &&
          ['flutter', 'dart'].contains(e.value['sdk']) &&
          e.key.isNotEmpty,
      'invalid or duplicate package',
    );
  }
  final head = await _inspectGit(root, ['rev-parse', 'HEAD']);
  final results = <String, RowData>{};
  Future<RowData> task(String key) async {
    final RowData item = packages[key];
    final String sdk = item['sdk'];
    final records = <String, RowData>{};
    for (final (mode, command) in [
      ('reference', 'get'),
      ('minimum', 'downgrade'),
    ]) {
      records[mode] = await _trialCopy(root, head, (copy) async {
        final package = Directory(
          p.normalize(
            p.joinAll([copy.path, ...(item['path'] as String).split('/')]),
          ),
        );
        final spec = File(p.join(package.path, 'pubspec.yaml'));
        _allowed(
          package.existsSync() &&
              _unlinked(package) &&
              spec.existsSync() &&
              _unlinked(spec),
          'package folder',
        );
        final code = await run(package, [sdk, 'pub', command, '--offline']);
        final lock = await _testLock(package);
        final status = code == 0 ? await run(package, [sdk, 'test']) : null;
        return <String, dynamic>{'resolve': code, 'test': status, 'lock': lock};
      });
    }
    bool ok(String mode) =>
        records[mode]!['resolve'] == 0 && records[mode]!['test'] == 0;
    return {
      'records': records,
      'passed': ok('reference') && ok('minimum'),
      'regression': ok('reference') && !ok('minimum'),
    };
  }

  for (final batch in plan) {
    final rows = await Future.wait(
      batch.values.map((key) async {
        final blocked = deps[key]!
            .where((k) => results[k]!['passed'] != true)
            .toList();
        final row = blocked.isNotEmpty
            ? <String, dynamic>{'passed': false, 'blocked': blocked}
            : await task(key);
        return MapEntry(key, row);
      }),
    );
    results.addEntries(rows);
  }
  return {
    'commit': head,
    'packages': results,
    'waves': plan,
    'passed': results.values.every((r) => r['passed'] == true),
  };
}
