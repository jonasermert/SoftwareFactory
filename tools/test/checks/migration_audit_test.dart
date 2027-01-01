import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../../checks/migration_audit.dart';

void main() {
  test('runtime review accounts for every flagged path exactly once', () async {
    final inventory = await audit(Directory.current);
    final guide = await File('docs/contracts/runtime-review.md').readAsString();
    final paths = RegExp(r'\[([^\]]+)\]\(\.\./\.\./([^)]+)\)')
        .allMatches(guide)
        .map((match) {
          expect(match.group(1), match.group(2));
          return match.group(2)!;
        });
    expect(paths, unorderedEquals(inventory.references.keys));
  });
  test(
    'direct runtime invocations catch split lines without logging arguments',
    () {
      final report = MigrationAudit()
        ..inspect('lib/tool.dart', """
// Process.start('node', ['ignore']);
final node = tree.root;
await Process.start(
  '/usr/bin/node', ['private']);
Process.runSync('bash', ['-c', 'private']);
await Process.run(r'C:\\Program Files\\nodejs\\node.exe', ['private']);
await Process.run('dart', ['run', 'tool.dart']);
await Process.run('pwsh', ['private']);
""");
      expect(report.references['lib/tool.dart'], [3, 5, 6, 8]);
      expect(jsonEncode(report.toJson()), isNot(contains('private')));
      expect(report.clear, isFalse);
    },
  );

  test(
    'HTML review binds generated Dart and Flutter exemptions to content',
    () {
      final report = MigrationAudit();
      for (final name in [
        'tools/layers.template.html',
        'docs/tools/layers.html',
        'apps/factory_dashboard/web/index.html',
        'examples/widget_gallery/web/index.html',
      ]) {
        final html = File(name).readAsStringSync().replaceAll('\r\n', '\n');
        report.inspect(name, html.replaceAll('\n', '\r\n'));
        expect(report.references, isNot(contains(name)));
        report.inspect(name, '$html\n<script>extra()</script>');
        expect(report.references[name], isNotEmpty);
      }
      expect(report.clear, isFalse);
    },
  );
  test('embedded applications and event handlers expose line numbers only', () {
    final report = MigrationAudit()
      ..inspect(
        'other.HTML',
        '<main>\n<ScRiPt\n src="other.js"></script>\n</main>',
      )
      ..inspect('app.htm', '<button\n onclick = "private()">Run</button>')
      ..inspect('input.xhtml', '<a href="javascript:private()">click</a>')
      ..inspect('docs/index.html', '<p>Some text</p>');
    expect(report.references, {
      'other.HTML': [2],
      'app.htm': [2],
      'input.xhtml': [1],
    });
    expect(jsonEncode(report), isNot(contains('private')));
  });
  test(
    'only the unchanged forwarding entry points qualify, including on CRLF',
    () {
      for (final path in [
        'start.sh',
        'infrastructure/pi/start.sh',
        'infrastructure/mac-check.sh',
        'scripts/check_quality.sh',
        'scripts/setup-labels.sh',
        'scripts/build-windows.ps1',
        'scripts/publish-windows.ps1',
        'scripts/package-windows.ps1',
      ]) {
        final contents = File(path).readAsLinesSync().join('\r\n');
        final report = MigrationAudit()..inspect(path, contents);
        expect(report.launchers, [path]);
        expect(report.clear, isTrue);
        report.inspect(path, '$contents\r\npython app.py');
        expect(report.clear, isFalse);
        expect(report.legacyFiles, 1);
      }
    },
  );
  test(
    'separates sources, tests, extensionless tools and native configuration',
    () {
      final report = MigrationAudit()
        ..inspect('scripts/tool.py', '')
        ..inspect('scripts/task', '#!/usr/bin/env python3\n')
        ..inspect('apps/web/tests/setup.mjs', '')
        ..inspect('apps/web/src/View.tsx', '')
        ..inspect('apps/factory_windows/windows/runner/main.cpp', '')
        ..inspect('deploy.sh', 'exec dart custom.dart')
        ..inspect('.github/workflows/native.yml', 'run: dart test');
      expect(report.legacyFiles, 5);
      expect(report.groups['JavaScript tests'], ['apps/web/tests/setup.mjs']);
      expect(report.groups['TypeScript source'], ['apps/web/src/View.tsx']);
      expect(report.references, isEmpty);
    },
  );
  test(
    'runtime review includes workflow and Dart commands with line numbers only',
    () {
      final report = MigrationAudit()
        ..inspect(
          'tools/build.dart',
          "// no execution\\nrun('python3', ['sensitive']);".replaceAll(
            r'\n',
            '\n',
          ),
        )
        ..inspect(
          '.github/workflows/ci.yml',
          'steps:\n  - uses: actions/setup-node@v4',
        )
        ..inspect(
          'infrastructure/compose.reference.yaml',
          'command: python -m scripts.dashboard',
        )
        ..inspect('compose.ghcr.yaml', 'command: python -m scripts.dashboard')
        ..inspect('compose.yaml', 'command: python -m scripts.dashboard');
      expect(report.references['tools/build.dart'], [2]);
      expect(report.references['.github/workflows/ci.yml'], [2]);
      expect(report.references['compose.yaml'], [1]);
      expect(report.references['infrastructure/compose.reference.yaml'], [1]);
      expect(report.references['compose.ghcr.yaml'], [1]);
      expect(report.clear, isFalse);
      expect(jsonEncode(report), isNot(contains('sensitive')));
    },
  );
}
