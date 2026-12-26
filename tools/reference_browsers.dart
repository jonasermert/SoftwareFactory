import 'dart:io';
import 'dart:isolate';

import 'package:factory_browser/browser_names.dart';
import 'package:yaml/yaml.dart';

typedef BrowserRunner = Future<int> Function(
  String executable,
  List<String> arguments,
  Map<String, String> environment,
);

/// Report the actual driver selected by the workspace, including overrides.
Future<String?> playwrightVersion() async {
  final uri = await Isolate.resolvePackageUri(
    Uri.parse('package:playwright/playwright.dart'),
  );
  if (uri == null || uri.scheme != 'file') return null;
  final manifest = File.fromUri(uri.resolve('../pubspec.yaml'));
  if (!manifest.existsSync()) return null;
  final data = loadYaml(await manifest.readAsString());
  final version = data['version'];
  if (data['name'] != 'playwright' ||
      version is! String ||
      !RegExp(r'^\d+\.\d+\.\d+([-+][\w.-]+)?$').hasMatch(version))
    return null;
  return 'Dart Playwright $version';
}

/// Exercise every selected engine, even after a failure in an earlier run.
Future<int> referenceBrowsers(
  Directory root,
  BrowserRunner run, {
  String? only,
  String? grep,
}) async {
  if (only != null && !browsers.contains(only)) return 64;
  final cli = File.fromUri(
    root.absolute.uri.resolve('packages/factory_browser/bin/contracts.dart'),
  );
  var failed = false;
  for (final name in only == null ? browsers : [only]) {
    stdout.writeln('Testing $name');
    try {
      final result = await run(
        Platform.resolvedExecutable,
        [
          'run',
          cli.path,
          '--reference',
          if (grep != null) ...['--grep', grep],
          name,
        ],
        {'FACTORY_BROWSER': name},
      );
      if (result != 0) failed = true;
    } on ProcessException {
      stderr.writeln('Could not launch Playwright for $name');
      failed = true;
    }
  }
  return failed ? 1 : 0;
}

Future<void> main(List<String> args) async {
  if (args.length == 1 && args.first == '--version') {
    final driver = await playwrightVersion();
    if (driver == null) {
      exitCode = 1;
      return;
    }
    stdout.writeln(driver);
    return;
  }
  final single = args.firstOrNull == '--single';
  if (single) args = args.skip(1).toList();
  if (args.isNotEmpty &&
      !(args.length == 2 && const {'--grep', '-g'}.contains(args.first))) {
    stderr.writeln('Use [--single] [--grep PATTERN] or --version');
    exitCode = 64;
    return;
  }
  final root = Directory.fromUri(Platform.script.resolve('../'));
  final engine = Platform.environment['FACTORY_BROWSER'];
  exitCode = await referenceBrowsers(
    root,
    (program, argv, env) async {
      final child = await Process.start(
        program,
        argv,
        workingDirectory: root.path,
        environment: env,
        mode: ProcessStartMode.inheritStdio,
      );
      return child.exitCode;
    },
    grep: args.isEmpty ? null : args.last,
    only: !single
        ? null
        : (engine == null || engine.isEmpty ? 'chromium' : engine),
  );
}
