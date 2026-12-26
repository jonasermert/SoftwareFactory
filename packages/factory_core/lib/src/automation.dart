import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'github.dart';
import 'policy.dart';
import 'project_registry.dart';

/// Write only a declared file under the trusted factory directory. Temporary
/// files are created in a private directory on the same filesystem.
File factoryResource(Directory root, String name) {
  final base = root.resolveSymbolicLinksSync();
  final target = p.normalize(p.join(base, 'factory', name));
  if (!p.isWithin(p.join(base, 'factory'), target))
    throw const FormatException('External resource');
  var path = base;
  for (final part in p.split(p.relative(target, from: base))) {
    path = p.join(path, part);
    if (FileSystemEntity.isLinkSync(path))
      throw const FormatException('Linked resource');
  }
  return File(target);
}

void writeResource(File file, String content) {
  file.parent.createSync(recursive: true);
  final temp = file.parent.createTempSync('.generate-');
  try {
    final next = File(p.join(temp.path, 'next'))
      ..writeAsStringSync(content, flush: true);
    next.renameSync(file.path);
  } finally {
    temp.deleteSync(recursive: true);
  }
}

List<String> synchronizeRouting(Directory root, {bool write = false}) {
  String input(String name) =>
      File(p.join(root.path, 'config', name)).readAsStringSync();
  final projects = parseProjectRegistry(input('projects.yaml'));
  final limits = FactoryPolicy.parse(input('settings.yaml'));
  final repos = [
    for (final entry in projects.values) entry['repository'] as String,
  ];
  String read(String path) =>
      factoryResource(root, path).readAsStringSync().replaceAll('\r\n', '\n');
  final before = read('factory.yaml').split('\nrepositories:\n');
  if (before.length != 2)
    throw const FormatException('Invalid repository block');
  final after = before.last.split('workerDefaults:\n');
  if (after.length != 2) throw const FormatException('Invalid worker block');
  final entries =
      [
        for (final repo in repos)
          '  - owner: ${repo.split("/").first}\n    name: ${repo.split("/").last}\n',
      ].join();
  final resources = {
    'factory.yaml':
        '${before.first}\nrepositories:\n${entries}workerDefaults:\n${after.last}',
  };
  final regex = RegExp(r'^      repos: .*', multiLine: true);
  for (final automation in ['factory-ready', 'issue-mentioned']) {
    final name = 'automations/$automation/automation.md';
    final current = read(name);
    if (regex.allMatches(current).length != 1)
      throw FormatException('Filter missing in $automation');
    resources[name] = current.replaceFirst(
      regex,
      '      repos: [${repos.map(jsonEncode).join(", ")}]',
    );
  }
  resources['skills/project-routing/SKILL.md'] = [
    '---',
    'name: project-routing',
    'description: Use on intake and before each write to bind the issue to one target.',
    '---',
    '# Declassified projects',
    '',
    'Only edit the repository of the original issue. For each objective',
    'the following limits and existing project architecture.',
    '',
    for (final item in projects.values)
      "- ${item['repository']} (${item['type']}, ${item['name']}) — ${item['scope']}",
    '',
    'Schedule per order ${limits.timeoutMinutes} Minutes.',
    'Maximal ${limits.maxReviewRounds} Review rounds and ${limits.maxRepairAttempts} Repair tests.',
    if (limits.budgetUsd != null)
      'Planning budget ${limits.budgetUsd} USD. Without cost measurement, pause.',
    '',
  ].join('\n');
  final changed = [
    for (final name in resources.keys)
      if (!factoryResource(root, name).existsSync() ||
          read(name) != resources[name])
        name,
  ];
  if (write) {
    for (final name in changed) {
      writeResource(factoryResource(root, name), resources[name]!);
    }
  }
  return [for (final name in changed) 'factory/$name'];
}

typedef LabelCommand = Future<String> Function(List<String> args);
Future<String> _gh(List<String> args) async {
  final result = await Process.run(
    'gh',
    args,
    environment: {
      'GH_PROMPT_DISABLED': '1',
      'GH_DEBUG': '',
      'GH_HOST': 'github.com',
    },
  );
  if (result.exitCode != 0)
    throw const ProcessException('gh', [], 'Label command failed');
  return result.stdout as String;
}

/// Preserve existing descriptions and colors. No edits or force flag.
Future<void> setupLabels(
  String repository, {
  LabelCommand execute = _gh,
}) async {
  if (!validRepository(repository)) throw const FormatException('Repository');
  final result = await execute([
    'label',
    'list',
    '--repo',
    repository,
    '--limit',
    '1000',
    '--json',
    'name',
    '--jq',
    '.[].name',
  ]);
  final known = const LineSplitter().convert(result.toLowerCase()).toSet();
  for (final (label, color, description) in [
    ('factory-ready', '0969DA', 'Reviewed issue handed over to Warp'),
    (
      'factory:SoftwareFactory',
      '8250DF',
      'Questions and approvals for the ongoing factory task',
    ),
  ]) {
    if (!known.contains(label.toLowerCase())) {
      await execute([
        'label',
        'create',
        label,
        '--repo',
        repository,
        '--color',
        color,
        '--description',
        description,
      ]);
    }
  }
}
