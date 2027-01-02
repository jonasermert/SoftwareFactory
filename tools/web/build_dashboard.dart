import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Names and license texts of every package that [name] needs at run time.
Map<String, String> packageLicenses(File config, String name) {
  final folders = {
    for (final entry in jsonDecode(config.readAsStringSync())['packages'])
      entry['name'] as String: p.fromUri(
        config.parent.uri.resolve(entry['rootUri']),
      ),
  };
  final found = <String, String>{};
  final open = [name], seen = {name};
  while (open.isNotEmpty) {
    final package = open.removeLast();
    final folder =
        folders[package] ?? (throw StateError('Package $package is missing'));
    final license = File(p.join(folder, 'LICENSE'));
    if (license.existsSync()) {
      found[package] = license.readAsStringSync().trim();
    }
    final needs = loadYaml(
      File(p.join(folder, 'pubspec.yaml')).readAsStringSync(),
    )['dependencies'];
    for (final next in (needs as Map? ?? {}).keys.cast<String>()) {
      if (seen.add(next)) open.add(next);
    }
  }
  return {for (final key in found.keys.toList()..sort()) key: found[key]!};
}

/// Compiles the dashboard and collects everything a browser needs in [output].
/// The result has no outside dependencies, so it also works without internet.
Future<void> buildDashboard(
  Directory root,
  Directory output, {
  String? dart,
}) async {
  final app = p.join(root.path, 'apps', 'factory_dashboard');
  final config = File(p.join(root.path, '.dart_tool', 'package_config.json'));
  if (!config.existsSync()) {
    throw StateError('Run flutter pub get in the repository first');
  }
  final version = loadYaml(
    File(p.join(app, 'pubspec.yaml')).readAsStringSync(),
  )['version'];
  if (output.existsSync()) {
    // Only an earlier build may be replaced, never a folder with other files.
    if (output.listSync().isNotEmpty &&
        !File(p.join(output.path, 'main.dart.js')).existsSync()) {
      throw StateError('${output.path} holds other files');
    }
    output.deleteSync(recursive: true);
  }
  output.createSync(recursive: true);
  final script = File(p.join(output.path, 'main.dart.js'));
  final result = await Process.run(dart ?? Platform.resolvedExecutable, [
    'compile',
    'js',
    '-O2',
    '--no-source-maps',
    '--packages=${config.path}',
    '-o',
    script.path,
    p.join(app, 'web', 'main.dart'),
  ]);
  if (result.exitCode != 0) {
    throw StateError('${result.stdout}${result.stderr}'.trim());
  }
  File('${script.path}.deps').deleteSync();
  Directory(p.join(output.path, 'fonts')).createSync();
  for (final name in [
    'index.html',
    'styles.css',
    'favicon.png',
    'fonts/Geist.ttf',
    'fonts/GeistMono.ttf',
    'fonts/OFL.txt',
  ]) {
    File(p.join(app, 'web', name)).copySync(p.join(output.path, name));
  }
  final licenses = {
    ...packageLicenses(config, 'factory_dashboard'),
    'Material Design Icons': File(p.join(app, 'web', 'icons-license.txt'))
        .readAsStringSync()
        .trim(),
  };
  final line = '-' * 80;
  File(p.join(output.path, 'NOTICES')).writeAsStringSync(
    licenses.entries.map((e) => '${e.key}\n\n${e.value}\n').join('$line\n'),
  );
  File(p.join(output.path, 'version.json')).writeAsStringSync(
    jsonEncode({
      'app_name': 'factory_dashboard',
      'version': version,
      'package_name': 'factory_dashboard',
    }),
  );
}

Future<void> main(List<String> args) async {
  final root = Directory.current.absolute;
  if (!File(p.join(root.path, 'apps', 'factory_dashboard', 'web', 'main.dart'))
      .existsSync()) {
    stderr.writeln('Run this from the repository root');
    exitCode = 64;
    return;
  }
  final output = Directory(
    p.absolute(
      args.isEmpty ? 'apps/factory_dashboard/build/dart-web' : args.single,
    ),
  );
  try {
    await buildDashboard(root, output);
    stdout.writeln('Dashboard built in ${p.relative(output.path)}');
  } on StateError catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  }
}
