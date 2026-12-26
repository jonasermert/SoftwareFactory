import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;

/// Release compiled test kernels between groups. Each server suite imports
/// Drift and the application server, so a single VM retains gigabytes of
/// temporary kernels even with one active suite.
List<List<String>> serverBatches(Directory member, {int limit = 10}) {
  if (limit < 1) throw ArgumentError.value(limit);
  final dir = Directory(p.join(member.path, 'test'));
  if (FileSystemEntity.isLinkSync(dir.path))
    throw StateError('Linked test root');
  final paths = <String>[];
  for (final entry in dir.listSync(recursive: true, followLinks: false)) {
    if (entry is Link) throw StateError('Linked test entry');
    if (entry is File && entry.path.endsWith('_test.dart')) {
      paths.add(p.relative(entry.path, from: member.path));
    }
  }
  if (paths.isEmpty) throw StateError('No server suites found');
  paths.sort();
  return [
    for (var start = 0; start < paths.length; start += limit)
      paths.skip(start).take(limit).toList(),
  ];
}

/// The default job runs only the Dart workspace. Reference comparisons are local.
Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    stderr.writeln('No arguments expected');
    exitCode = 64;
    return;
  }
  final root = File.fromUri(Platform.script).parent.parent;
  for (final member in factoryDartTestPackages) {
    final directory = Directory(p.join(root.path, member));
    final groups = member == 'packages/factory_server'
        ? serverBatches(directory)
        : [<String>[]];
    for (final (index, files) in groups.indexed) {
      stdout.writeln('Testing $member (${index + 1}/${groups.length})');
      final child = await Process.start(
        Platform.resolvedExecutable,
        ['test', '--concurrency=1', ...files],
        workingDirectory: directory.path,
        includeParentEnvironment: false,
        environment: {
          ...checkoutEnvironment(Platform.environment),
          'FACTORY_DART_SELF_CHECK': '1',
        },
        mode: ProcessStartMode.inheritStdio,
      );
      exitCode = await child.exitCode;
      if (exitCode != 0) return;
    }
  }
}
