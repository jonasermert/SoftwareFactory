import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Only the exact native entry points are exempt from the application source
/// count. Adding shell behavior to an existing launcher fails the same gate.
const _launchers = {
  'infrastructure/pi/start.sh': r'''#!/bin/sh
set -eu
cd "$(dirname "$0")"
exec ./pi "$@"''',
  'start.sh': r'''#!/bin/sh
set -eu
umask 077
exec dart "$(dirname "$0")/tools/start.dart" "$@"''',
  'infrastructure/mac-check.sh': r'''#!/bin/sh
set -eu
exec dart "$(dirname "$0")/../tools/checks/mac_check.dart" "$@"''',
  'scripts/check_quality.sh': r'''#!/bin/sh
set -eu
exec dart "$(dirname "$0")/../tools/check_quality.dart" "$@"''',
  'scripts/setup-labels.sh': r'''#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
exec dart packages/factory_cli/bin/factory.dart setup-labels "$@"''',
  'scripts/build-windows.ps1': r'''& dart "$PSScriptRoot/../tools/windows/windows_launcher.dart" build @args
exit $LASTEXITCODE''',
  'scripts/package-windows.ps1': r'''& dart "$PSScriptRoot/../tools/windows/windows_launcher.dart" package @args
exit $LASTEXITCODE''',
  'scripts/publish-windows.ps1': r'''& dart "$PSScriptRoot/../tools/windows/windows_launcher.dart" publish @args
exit $LASTEXITCODE''',
};

const _legacy = {
  '.py': 'Python',
  '.pyw': 'Python',
  '.pyz': 'Python',
  '.mjs': 'JavaScript',
  '.cjs': 'JavaScript',
  '.js': 'JavaScript',
  '.jsx': 'JavaScript',
  '.ts': 'TypeScript',
  '.tsx': 'TypeScript',
  '.mts': 'TypeScript',
  '.cts': 'TypeScript',
  '.bash': 'Shell',
  '.sh': 'Shell',
  '.zsh': 'Shell',
  '.ps1': 'PowerShell',
  '.psm1': 'PowerShell',
  '.bat': 'Batch',
  '.cmd': 'Batch',
};

final _interpreter = RegExp(
  r'^#![^\r\n]*\b(python[0-9.]*|node|bash|sh|pwsh|zsh)\b',
);
final _runtime = RegExp(
  r'''(?:\b(?:python(?:3(?:\.\d+)?)?|pip3?|node|npm|npx|pyinstaller|setup-python|setup-node|unittest)\b|\.pyz\b|\.py\b|\.mjs\b)''',
  caseSensitive: false,
);
final _invoke = RegExp(
  r'''(?:\b(?:python(?:3(?:\.\d+)?)?|pip3?|npm|npx|pyinstaller|setup-python|setup-node|unittest)\b|\.pyz\b|\.py\b|\.mjs\b)''',
  caseSensitive: false,
);

// Match process calls, not every variable or data field called "node".
// Include multiline calls, absolute paths and raw Windows string literals.
final _directRuntime = RegExp(
  r'''\bProcess\s*\.\s*(?:runSync|run|start)\s*\(\s*r?['"](?:[^'"\r\n]*[\\/])?(?:node(?:js)?|(?:ba|da|z)?sh|pwsh|powershell)(?:\.exe)?['"]''',
  caseSensitive: false,
);

const _html = {'.html', '.htm', '.xhtml'};
final _htmlRuntime = RegExp(
  r'(?:<script\b|\bon[a-z]+\s*=|\b(?:javascript|vbscript)\s*:)',
  caseSensitive: false,
);

// These two pages are a Dart build product and its inert template. Bind the
// exception to reviewed bytes, never a filename or a compiler-looking prefix.
const _layers = {
  'docs/tools/layers.html':
      'a021df1fc8ebaed3a05e2d3b9c52f0c8eac6e19c33518d9660f44352632b901f',
  'tools/layers.template.html':
      '0afc878e5b901645bd0e126449004880b851cf151c47a914626b5980d3df0d06',
};

class MigrationAudit {
  final groups = <String, List<String>>{};
  final launchers = <String>[];
  final references = <String, List<int>>{};
  int get legacyFiles =>
      groups.values.fold(0, (count, rows) => count + rows.length);
  bool get clear => legacyFiles == 0 && references.isEmpty;

  void inspect(String path, String content) {
    final extension = p.posix.extension(path).toLowerCase();
    final expected = _launchers[path];
    if (expected != null &&
        content.replaceAll('\r\n', '\n').trimRight() == expected) {
      launchers.add(path);
      return;
    }
    final language =
        _legacy[extension] ??
        (extension.isEmpty ? _interpreter.firstMatch(content)?.group(1) : null);
    if (language != null) {
      final tests =
          path.startsWith('tests/') ||
          path.contains('/tests/') ||
          path.contains('/test/') ||
          path.contains('.spec.');
      (groups['$language ${tests ? 'tests' : 'source'}'] ??= []).add(path);
      return;
    }
    if (_html.contains(extension)) {
      final digest = _layers[path];
      if (digest != null &&
          sha256
                  .convert(utf8.encode(content.replaceAll('\r\n', '\n')))
                  .toString() ==
              digest)
        return;
      final flutter = path == 'examples/widget_gallery/web/index.html';
      for (final (n, line) in const LineSplitter().convert(content).indexed) {
        if (flutter &&
                line.trim() ==
                    '<script src="flutter_bootstrap.js" async></script>' ||
            path == 'apps/factory_dashboard/web/index.html' &&
                line.trim() == '<script src="main.dart.js" defer></script>')
          continue;
        if (_htmlRuntime.hasMatch(line)) (references[path] ??= []).add(n + 1);
      }
      return;
    }
    if (path == 'tools/checks/migration_audit.dart' ||
        path.startsWith('tools/test/') ||
        path.contains('/test/') ||
        path.startsWith('test/'))
      return;
    final config =
        path.startsWith('.github/workflows/') ||
        p.posix.basename(path).startsWith('Dockerfile') ||
        RegExp(r'^(?:docker-)?compose(?:\.[\w-]+)*\.ya?ml$')
            .hasMatch(p.posix.basename(path));
    if (config || extension == '.dart') {
      final pattern = config ? _runtime : _invoke;
      final calls = <int>{};
      if (extension == '.dart' && content.contains('Process')) {
        var offset = 0, line = 0;
        final newline = RegExp(r'\r\n?|\n');
        for (final match in _directRuntime.allMatches(content)) {
          line += newline
              .allMatches(content.substring(offset, match.start))
              .length;
          calls.add(line);
          offset = match.start;
        }
      }
      for (final (n, line) in const LineSplitter().convert(content).indexed) {
        final trimmed = line.trimLeft();
        if (trimmed.startsWith('//') || trimmed.startsWith('#')) continue;
        if (calls.contains(n) || pattern.hasMatch(line)) {
          (references[path] ??= []).add(n + 1);
        }
      }
    }
  }

  Map<String, dynamic> toJson() => {
    'files': legacyFiles,
    'sources': groups,
    'launchers': launchers,
    'runtimeReview': references,
    'clear': clear,
  };
}

Future<MigrationAudit> audit(Directory root) async {
  final result = await Process.run(
    'git',
    ['ls-files', '-z'],
    workingDirectory: root.path,
    stdoutEncoding: utf8,
  );
  if (result.exitCode != 0) throw StateError('Cannot list tracked files');
  final audit = MigrationAudit();
  for (final path
      in (result.stdout as String).split('\x00').where((v) => v.isNotEmpty)) {
    final ext = p.posix.extension(path).toLowerCase();
    if (!_legacy.containsKey(ext) &&
        !_html.contains(ext) &&
        !['', '.yaml', '.yml', '.dart'].contains(ext) &&
        !p.posix.basename(path).startsWith('Dockerfile'))
      continue;
    final file = File(p.joinAll([root.path, ...p.posix.split(path)]));
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException('Expected regular tracked file', path);
    }
    final data =
        (ext.isEmpty ||
            _launchers.containsKey(path) ||
            !_legacy.containsKey(ext))
        ? utf8.decode(await file.readAsBytes(), allowMalformed: true)
        : '';
    audit.inspect(path, data);
  }
  return audit;
}

Future<void> main(List<String> args) async {
  if (!args.every({'--json', '--require-dart-only'}.contains) ||
      args.toSet().length != args.length) {
    stderr.writeln(
      'dart run tools/checks/migration_audit.dart [--json] [--require-dart-only]',
    );
    exitCode = 64;
    return;
  }
  final report = await audit(
    File.fromUri(Platform.script).parent.parent.parent,
  );
  if (args.contains('--json')) {
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
  } else {
    for (final entry in report.groups.entries) {
      stdout.writeln('${entry.key}  ${entry.value.length}');
    }
    stdout.writeln('Native Dart launchers  ${report.launchers.length}');
    stdout.writeln(
      'Runtime references to review  ${report.references.length} files',
    );
    for (final entry in report.references.entries) {
      stdout.writeln('  ${entry.key} ${entry.value.join(", ")}');
    }
    stdout.writeln(
      'Use --json for paths. Source inventory alone cannot verify feature parity.',
    );
  }
  if (args.contains('--require-dart-only') && !report.clear) exitCode = 1;
}
