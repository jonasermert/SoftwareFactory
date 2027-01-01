part of '../../factory_server.dart';

typedef HostStep = Future<String> Function(Directory copy, List<String> args);

Future<String> _copyHostPackage(Directory root, Directory target) async {
  _allowed(
    !FileSystemEntity.isLinkSync(root.path) &&
        File(p.join(root.path, 'pubspec.yaml')).existsSync(),
    'package',
  );
  final hashes = <String, String>{};
  const skip = {
    '.git',
    '.dart_tool',
    'build',
    '.idea',
    '.gradle',
    'Pods',
    'node_modules',
    '.plugin_symlinks',
  };
  Future<void> copy(Directory from, Directory into) async {
    await into.create();
    await for (final entry in from.list(followLinks: false)) {
      final name = p.basename(entry.path);
      if (skip.contains(name)) continue;
      final path = p.join(into.path, name);
      if (entry is Directory) {
        await copy(entry, Directory(path));
      } else {
        _allowed(
          entry is File &&
              FileSystemEntity.typeSync(entry.path, followLinks: false) ==
                  FileSystemEntityType.file,
          'linked file',
        );
        final file = await (entry as File).copy(path);
        final relative = p.split(p.relative(path, from: target.path)).join('/');
        hashes[relative] = await _labHash(file);
      }
    }
  }

  _allowed(!p.isWithin(root.resolveSymbolicLinksSync(), target.path));
  await copy(root, target);
  return _digest(lab.canonicalEvidenceJson(hashes));
}

Directory _installedFlutter() {
  final bin = _tool(Platform.isWindows ? 'flutter.bat' : 'flutter');
  if (bin == null) throw const FormatException('Flutter unavailable');
  return File(bin).parent.parent;
}

Future<String> _runHostStep(Directory copy, List<String> args) async {
  final sdk = _FlutterInstall.read('local=${_installedFlutter().path}');
  final version = args.first == '--version';
  final data = BytesBuilder();
  final result = await _trialExec(
    sdk.dart,
    [sdk.snapshot, '--suppress-analytics', ...args],
    copy,
    900,
    onBytes: (chunk, {required isError}) {
      if (version && !isError && data.length <= 262144) data.add(chunk);
    },
  );
  if (result != 0)
    throw ProcessException('flutter', args, 'Step failed', result);
  if (data.length > 262144) throw const FormatException();
  return utf8.decode(data.takeBytes());
}

RowData compareFlutterHosts(RowData before, RowData after) {
  _allowed(
    (before['host'] as String).toLowerCase() !=
        (after['host'] as String).toLowerCase(),
    'two different host labels required',
  );
  final RowData left = before['packages'], right = after['packages'];
  final result = <String, dynamic>{};
  for (final name in {...left.keys, ...right.keys}) {
    final a = left[name], b = right[name];
    if (a == null || b == null || a['passed'] != true || b['passed'] != true) {
      result[name] = {'state': 'incomplete'};
    } else if (a['source'] != b['source'] ||
        !const DeepCollectionEquality().equals(a['sdk'], b['sdk'])) {
      result[name] = {'state': 'different-inputs'};
    } else {
      result[name] = {
        'state': 'comparable',
        'deltaMs': {
          for (final key in (b['steps'] as RowData).keys)
            key:
                (b['steps'][key]['ms'] as int) - (a['steps'][key]['ms'] as int),
        },
      };
    }
  }
  return result;
}

/// Runs trusted, stand-alone packages. A distinct host label alone cannot
/// establish that two samples came from different hardware.
Future<RowData> checkFlutterHost(
  String label,
  List<Directory> packages, {
  bool offline = true,
  HostStep invoke = _runHostStep,
  File? output,
  File? baseline,
}) async {
  _allowed(
    RegExp(r'^[A-Za-z0-9_-]{1,48}$').hasMatch(label) && packages.isNotEmpty,
    'host and packages',
  );
  final previous = baseline == null ? null : _toolJson(baseline);
  final names = [
    for (final f in packages) p.basename(p.normalize(f.absolute.path)),
  ];
  _allowed(names.toSet().length == names.length, 'duplicate package name');
  if (output != null)
    _allowed(
      FileSystemEntity.typeSync(output.path, followLinks: false) ==
          FileSystemEntityType.notFound,
      'output exists',
    );
  final rows = <String, RowData>{};
  for (final (index, root) in packages.indexed) {
    final temp = await Directory.systemTemp.createTemp('factory-host-');
    try {
      final copy = Directory(
        p.join(temp.resolveSymbolicLinksSync(), 'project'),
      );
      final steps = <String, RowData>{};
      final row = <String, dynamic>{
        'source': await _copyHostPackage(root, copy),
        'steps': steps,
        'sdk': null,
      };
      rows[names[index]] = row;
      for (final step in {
        'version': ['--version', '--machine'],
        'dependencies': ['pub', 'get', if (offline) '--offline'],
        'analysis': ['analyze', '--no-pub'],
        'tests': ['test', '--no-pub'],
      }.entries) {
        final timer = Stopwatch()..start();
        String status;
        try {
          final text = await invoke(copy, step.value);
          if (step.key == 'version') {
            final info = decodeUniqueJson(text);
            if (info is! Map ||
                info['frameworkVersion'] is! String ||
                info['dartSdkVersion'] is! String)
              throw const FormatException();
            row['sdk'] = [info['frameworkVersion'], info['dartSdkVersion']];
          }
          status = 'passed';
        } on ProcessException {
          status = 'failed';
        } on TimeoutException {
          status = 'timeout';
        } on Exception {
          status = 'unavailable';
        } on TypeError {
          status = 'unavailable';
        }
        steps[step.key] = {'status': status, 'ms': timer.elapsedMilliseconds};
        if (status != 'passed') break;
      }
      row['passed'] = steps['tests']?['status'] == 'passed';
    } finally {
      await temp.delete(recursive: true);
    }
  }
  final result = <String, dynamic>{
    'host': label,
    'os': _platformName,
    'arch': _architecture,
    'at': DateTime.now().toUtc().toIso8601String().replaceFirst('Z', '+00:00'),
    'packages': rows,
    'release': null,
  };
  if (previous != null)
    result['comparison'] = compareFlutterHosts(previous, result);
  if (output != null) {
    final temp = await output.absolute.parent.createTemp('.host-');
    try {
      final file = File(p.join(temp.path, 'report.json'));
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(result),
        flush: true,
      );
      _moveNew(file, output.absolute);
    } finally {
      await temp.delete(recursive: true);
    }
  }
  return result;
}
