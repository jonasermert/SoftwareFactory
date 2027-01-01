part of '../../factory_server.dart';

typedef CandidateTest = Future<int> Function(Directory);

Future<int> _candidateGit(
  Directory cwd,
  List<String> args, {
  void Function(List<int>)? bytes,
}) async {
  final git = _tool(Platform.isWindows ? 'git.exe' : 'git');
  _allowed(git != null);
  return _trialExec(
    git!,
    [
      '--no-replace-objects',
      '--literal-pathspecs',
      '-c',
      'core.hooksPath=${Platform.isWindows ? 'NUL' : '/dev/null'}',
      '-c',
      'core.fsmonitor=false',
      '-c',
      'user.name=Factory',
      '-c',
      'user.email=local@example.invalid',
      '-c',
      'commit.gpgSign=false',
      ...args,
    ],
    cwd,
    120,
    environment: {
      'GIT_TERMINAL_PROMPT': '0',
      'GIT_NO_LAZY_FETCH': '1',
      'GIT_CONFIG_NOSYSTEM': '1',
      'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
    },
    onBytes: (chunk, {required isError}) {
      if (!isError) bytes?.call(chunk);
    },
  );
}

/// Candidate code may execute only when the CLI receives --test.
Future<int> trustedCandidateTest(Directory checkout) async {
  final flutter = _tool(Platform.isWindows ? 'flutter.bat' : 'flutter');
  _allowed(flutter != null);
  return _trialExec(flutter!, ['test'], checkout, 600);
}

Future<RowData> combineCandidates(
  Directory source,
  String base,
  List<String> heads, {
  CandidateTest? test,
}) async {
  _allowed(
    heads.isNotEmpty &&
        heads.length <= 16 &&
        {base, ...heads}.length == heads.length + 1,
  );
  for (final sha in [base, ...heads]) _sha(sha);
  final root = Directory(source.resolveSymbolicLinksSync());
  _allowed(
    await _inspectGit(root, ['rev-parse', '--is-bare-repository']) == 'false',
  );
  final candidates = <RowData>[];
  final report = <String, dynamic>{
    'base': base,
    'candidates': candidates,
    'combined': null,
    'status': 'planned',
  };
  final temp = await Directory.systemTemp.createTemp('combine-candidates-');
  try {
    Future<Directory> clone(String name, String head) async {
      final copy = await _isolatedCopy(
        root,
        head,
        temp,
        name,
        historical: true,
      );
      _allowed(await _candidateGit(copy, ['remote', 'remove', 'origin']) == 0);
      return copy;
    }

    final combined = await clone('combined', base);
    for (final (i, head) in heads.indexed) {
      final path = await clone('$i', head);
      _allowed(
        await _candidateGit(path, [
              'merge-base',
              '--is-ancestor',
              base,
              head,
            ]) ==
            0,
      );
      final code = await test?.call(path);
      candidates.add({'commit': head, 'exitCode': code});
      if (code != null && code != 0)
        return {...report, 'status': 'candidate-failed'};
      if (await _candidateGit(combined, [
            'merge',
            '--no-ff',
            '--no-edit',
            head,
          ]) !=
          0) {
        final conflicts = (await _inspectGit(combined, [
          'diff',
          '--name-only',
          '--diff-filter=U',
          '-z',
        ])).split('\x00').where((s) => s.isNotEmpty).toList();
        _allowed(conflicts.isNotEmpty);
        return {...report, 'status': 'conflict', 'conflicts': conflicts};
      }
    }
    report['combined'] = await _inspectGit(combined, [
      'rev-parse',
      'HEAD^{tree}',
    ]);
    if (test != null) {
      final code = await test(combined);
      report
        ..['exitCode'] = code
        ..['status'] = code == 0 ? 'passed' : 'combined-failed';
    }
    return report;
  } finally {
    await temp.delete(recursive: true);
  }
}

/// Generate a binary diff for the named tracked PNGs. Never include the rest
/// of the working tree or execute configured external diff programs.
Future<void> exportGoldenPatch(
  Directory checkout,
  File target,
  List<String> names,
) async {
  final root = Directory(checkout.resolveSymbolicLinksSync());
  final parent = Directory(target.absolute.parent.resolveSymbolicLinksSync());
  final output = File(p.join(parent.path, p.basename(target.absolute.path)));
  _allowed(
    names.isNotEmpty &&
        names.toSet().length == names.length &&
        !p.isWithin(root.path, output.path) &&
        _featureType(output.path) == FileSystemEntityType.notFound,
  );
  final top = await _inspectGit(root, ['rev-parse', '--show-toplevel']);
  _allowed(p.equals(Directory(top).resolveSymbolicLinksSync(), root.path));
  for (final name in names) {
    final parts = name.split('/');
    _allowed(
      name.endsWith('.png') &&
          !name.contains('\\') &&
          !name.contains(':') &&
          parts.contains('goldens') &&
          !parts.any(
            (s) => s.isEmpty || ['.', '..', '.git'].contains(s.toLowerCase()),
          ),
    );
    final file = File(p.joinAll([root.path, ...parts]));
    _allowed(
      file.existsSync() &&
          _unlinked(file) &&
          await _storageIdentity(file) != null,
    );
    final stream = await file.open();
    try {
      _allowed(
        const ListEquality<int>().equals(await stream.read(8), [
          137,
          80,
          78,
          71,
          13,
          10,
          26,
          10,
        ]),
      );
    } finally {
      await stream.close();
    }
    _allowed(
      await _candidateGit(root, ['ls-files', '--error-unmatch', '--', name]) ==
          0,
    );
  }
  final temp = await parent.createTemp('.golden-patch-');
  try {
    final file = File(p.join(temp.path, 'change.patch'));
    final sink = file.openWrite();
    try {
      _allowed(
        await _candidateGit(root, [
              'diff',
              '--binary',
              '--no-textconv',
              '--no-ext-diff',
              'HEAD',
              '--',
              ...names,
            ], bytes: sink.add) ==
            0,
      );
      await sink.flush();
    } finally {
      await sink.close();
    }
    _allowed(file.lengthSync() > 0);
    _moveNew(file, output);
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<String> diagnosticLocation(
  Directory checkout,
  RowData report, {
  String? editor,
}) async {
  final root = Directory(checkout.resolveSymbolicLinksSync());
  final head = await _inspectGit(root, ['rev-parse', 'HEAD']);
  _allowed(
    report['head'] == head &&
        (await _inspectGit(root, ['status', '--porcelain'])).isEmpty,
  );
  for (final row in report['findings']) {
    if (row['severity'] != 'error' || row['sourceMissing'] == true) continue;
    final String name = row['file'];
    _allowed(
      name.endsWith('.dart') &&
          !name.contains(':') &&
          !name.contains('\\') &&
          !name
              .split('/')
              .any(
                (s) =>
                    s.isEmpty || ['.', '..', '.git'].contains(s.toLowerCase()),
              ),
    );
    final file = File(p.joinAll([root.path, ...name.split('/')]));
    _allowed(
      file.existsSync() && p.isWithin(root.path, file.path) && _unlinked(file),
    );
    _allowed(
      await _candidateGit(root, ['ls-files', '--error-unmatch', '--', name]) ==
          0,
    );
    final [int line, int column] = row['start'] as List;
    final text = utf8.decode([32, ...await file.readAsBytes()]).substring(1);
    final lines = text.split(RegExp(r'\r\n?|\n'));
    _allowed(
      line > 0 &&
          column > 0 &&
          line <= lines.length &&
          column <= lines[line - 1].length + 1,
    );
    final location = '${file.path}:$line:$column';
    if (editor != null) {
      _allowed(['cursor', 'code'].contains(editor));
      String? executable;
      if (!Platform.isWindows) {
        executable = _tool(editor);
      } else if (editor == 'cursor') {
        executable = _windowsEditor('Cursor.exe');
      } else {
        for (final key in ['LOCALAPPDATA', 'ProgramFiles']) {
          final base = Platform.environment[key];
          if (base == null || !p.isAbsolute(base)) continue;
          final candidate = File(
            p.joinAll([
              base,
              if (key == 'LOCALAPPDATA') 'Programs',
              'Microsoft VS Code',
              'Code.exe',
            ]),
          );
          if (candidate.existsSync()) {
            executable = candidate.resolveSymbolicLinksSync();
            break;
          }
        }
        executable ??= _tool('Code.exe');
      }
      _allowed(
        executable != null &&
            await _trialExec(executable, ['--goto', location], root, 30) == 0,
      );
    }
    return location;
  }
  throw const FormatException('no error with source');
}
