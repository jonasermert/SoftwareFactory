part of '../../factory_server.dart';

const _probeSteps = {
  'minimum': [
    ['pub', 'downgrade'],
    ['test'],
  ],
  'generate': [
    ['pub', 'get'],
    ['run', 'build_runner', 'build'],
  ],
  'docs': [
    ['pub', 'get'],
    ['doc'],
  ],
  'snippets': [
    ['format', '--output=none', '.'],
    ['analyze'],
  ],
  'dry': [
    ['pub', 'publish', '--dry-run'],
  ],
  'example': [
    ['pub', 'get'],
    ['test'],
  ],
};

/// Run a fixed package operation on a private copy of the current files.
/// Unlike a Git trial this includes edits and untracked source files.
Future<RowData> packageProbe(List<String> args) async {
  _allowed(args.length == 4 && args.last == '--trusted');
  final commands = _probeSteps[args[2]];
  _allowed(commands != null);
  final source = Directory(Directory(args.first).resolveSymbolicLinksSync());
  final sdk = File(args[1]).resolveSymbolicLinksSync();
  final temp = await Directory.systemTemp.createTemp('factory-package-');
  try {
    final trial = Directory(
      p.join(temp.resolveSymbolicLinksSync(), 'candidate'),
    );
    _allowed(!p.isWithin(source.path, trial.path));
    await trial.create();
    Future<RowData> snapshot(Directory root, {bool copy = false}) async {
      final hashes = <String, dynamic>{};
      await for (final entry in root.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entry is Link) {
          _allowed(!copy, 'Linked checkout');
          continue;
        }
        final name = p.relative(entry.path, from: root.path);
        final segments = p.split(name);
        if (segments.any(const {'.dart_tool', 'build', '.git'}.contains))
          continue;
        _labPath(root, entry);
        if (entry is Directory) {
          if (copy)
            await Directory(p.join(trial.path, name)).create(recursive: true);
        } else if (entry is File) {
          final file = copy
              ? await entry.copy(p.join(trial.path, name))
              : entry;
          hashes[name] = await _labHash(file);
        }
      }
      return hashes;
    }

    final before = await snapshot(source, copy: true);
    var cwd = trial;
    if (args[2] == 'example') {
      cwd = Directory(p.join(trial.path, 'example'));
      final manifest = loadYaml(
        await File(p.join(trial.path, 'pubspec.yaml')).readAsString(),
      );
      _allowed(
        manifest is Map &&
            manifest['name'] is String &&
            RegExp(r'^[a-zA-Z_][a-zA-Z0-9_]*$').hasMatch(manifest['name']),
      );
      final file = File(p.join(cwd.path, 'pubspec_overrides.yaml'));
      await file.create(exclusive: true);
      await file.writeAsString(
        jsonEncode({
          'dependency_overrides': {
            manifest['name']: {'path': '..'},
          },
        }),
      );
    }
    final logs = <List>[];
    for (final command in commands!) {
      final out = <int>[], err = <int>[];
      final exit = await _trialExec(
        sdk,
        command,
        cwd,
        300,
        onBytes: (chunk, {required isError}) {
          final dest = isError ? err : out;
          dest.addAll(chunk);
          if (dest.length > 8192) dest.removeRange(0, dest.length - 8192);
        },
      );
      final tail = [...out, ...err];
      final text = utf8.decode(
        tail.skip(max(0, tail.length - 8192)).toList(),
        allowMalformed: true,
      );
      logs.add([command, exit, redactConsole(text)]);
      if (exit != 0) break;
    }
    return {
      'logs': logs,
      'changed': lab.packageChanges(before, await snapshot(trial)),
    };
  } finally {
    await temp.delete(recursive: true);
  }
}

/// A clean checkout is inspected at its verified HEAD, independently from
/// the working-copy probe above. Only predeclared SDK commands run.
typedef PackageCommand = Future<(int, String)> Function(
  List<String> argv,
  Directory copy,
);

Future<(int, String)> _packageTool(List<String> argv, Directory copy) async {
  final sdk =
      _tool(Platform.isWindows ? 'dart.exe' : 'dart') ??
      (Platform.isWindows ? _tool('dart.bat') : null);
  _allowed(sdk != null);
  final output = StringBuffer();
  final code = await _trialExec(sdk!, argv, copy, 900, output: output);
  return (code, redactConsole(output.toString()).replaceAll(copy.path, '.'));
}

Future<RowData> inspectPackage(
  Directory checkout,
  String version,
  String action, {
  required bool trusted,
  PackageCommand? run,
}) async {
  _allowed(
    trusted &&
        const [
          'doc',
          'snippets',
          'generate',
          'publish-preview',
        ].contains(action),
  );
  final source = Directory(checkout.resolveSymbolicLinksSync());
  final head = await _inspectGit(source, ['rev-parse', 'HEAD']);
  _allowed((await _inspectGit(source, ['status', '--porcelain'])).isEmpty);
  final findings = <Object>[];
  final report = <String, dynamic>{
    'commit': head,
    'sdk': version,
    'action': action,
    'findings': findings,
  };
  final temp = await Directory.systemTemp.createTemp('factory-check-');
  try {
    final copy = await _isolatedCopy(
      source,
      head,
      Directory(temp.resolveSymbolicLinksSync()),
      'source',
    );
    File file(String name) => File(p.join(copy.path, name));
    _allowed(_regularLocalFile(file('pubspec.yaml')));
    Future<(int, String)> execute(List<String> argv) =>
        (run ?? _packageTool)(argv, copy);
    final (exit, info) = await execute(['--version']);
    final found = RegExp(r'Dart SDK version:\s+(\S+)').firstMatch(info);
    _allowed(exit == 0 && found?[1] == version);
    _allowed((await execute(['pub', 'get', '--offline'])).$1 == 0);
    switch (action) {
      case 'snippets':
        final readme = file('README.md');
        _allowed(_regularLocalFile(readme) && readme.lengthSync() <= 1048576);
        final examples = lab.packageSnippets(await readme.readAsString());
        final output = Directory(p.join(copy.path, 'factory_snippets'));
        _allowed(
          examples.isNotEmpty &&
              _featureType(output.path) == FileSystemEntityType.notFound,
        );
        await _privateDirectory(output);
        for (final example in examples.entries) {
          final target = File(p.join(output.path, example.key));
          await target.create(exclusive: true);
          await target.writeAsString(example.value);
          for (final cmd in [
            ['format', target.path],
            ['analyze', '--fatal-infos', target.path],
          ]) {
            final (code, _) = await execute(cmd);
            if (code != 0) {
              findings.add([example.key, cmd.first, code]);
              break;
            }
          }
        }
      case 'generate':
        report['exitCode'] = (await execute([
          'run',
          'build_runner',
          'build',
          '--delete-conflicting-outputs',
        ])).$1;
        final status = await _inspectGit(copy, [
          'status',
          '--porcelain',
          '--untracked-files=all',
        ]);
        findings.addAll(const LineSplitter().convert(status));
      case 'doc':
        final output = Directory(p.join(copy.path, 'factory_doc'));
        _allowed(_featureType(output.path) == FileSystemEntityType.notFound);
        final (code, text) = await execute(['doc', '--output', output.path]);
        report['exitCode'] = code;
        report['index'] = _regularLocalFile(
          File(p.join(output.path, 'index.html')),
        );
        if (report['index'] != true) findings.add('index.html');
        for (final line in const LineSplitter().convert(text)) {
          if (RegExp(
            'unresolved|unreferenced',
            caseSensitive: false,
          ).hasMatch(line)) {
            findings.add(String.fromCharCodes(line.runes.take(300)));
          }
        }
      case 'publish-preview':
        final (code, text) = await execute(['pub', 'publish', '--dry-run']);
        report['exitCode'] = code;
        findings.addAll(lab.publicationWarnings(text));
        if (code != 0 && findings.isEmpty) findings.add('dry-run failed');
    }
    report['passed'] = findings.isEmpty && (report['exitCode'] ?? 0) == 0;
    return report;
  } finally {
    await temp.delete(recursive: true);
  }
}
