import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

final root = Directory('../..');
String read(String name) =>
    factoryResource(root, name).readAsStringSync().replaceAll('\r\n', '\n');

YamlMap metadata(String name) {
  final text = read(name);
  final end = text.indexOf('\n---\n', 4);
  if (!text.startsWith('---\n') ||
      end < 4 ||
      text.substring(end + 5).trim().isEmpty) {
    throw FormatException(
      'Invalid front matter or empty instructions in $name',
    );
  }
  return loadYaml(text.substring(4, end)) as YamlMap;
}

Set<String> members(String folder, String filename) => {
  for (final dir
      in Directory(
        '../../factory/$folder',
      ).listSync(followLinks: false).whereType<Directory>())
    if (File(p.join(dir.path, filename)).existsSync()) p.basename(dir.path),
};

void main() {
  final config = loadYaml(read('factory.yaml'));
  final flow = config['blueprint'];
  final stages = flow['stages'] as YamlMap;
  final profiles = parseProjectRegistry(
    File('../../config/projects.yaml').readAsStringSync(),
  );
  final repos =
      profiles.values.map((row) => row['repository'] as String).toList();
  const builders = [
    'write-docs',
    'implement',
    'implement-flutter',
    'implement-dart',
  ];
  const consult = ['research', 'product', 'architecture', 'ux', 'backend'];

  test('repository scope, runner images and registered dispatch filters', () {
    expect(config['schemaVersion'], 'v1alpha1');
    expect(config['repositories'], [
      for (final repo in repos)
        {'owner': repo.split('/').first, 'name': repo.split('/').last},
    ]);
    expect(config['workerDefaults']['runner'], 'linux-flutter');
    for (final family in ['flutter', 'dart']) {
      final worker = stages['implement-$family']['worker'];
      final runner = metadata('workers/$worker/worker.md')['runner'];
      expect(runner, 'linux-$family');
      final platform = loadYaml(read('runners/$runner.yaml'))['platform'];
      expect(
        platform['linux']['dockerImage'],
        family == 'flutter'
            ? 'ghcr.io/cirruslabs/flutter:stable'
            : 'dart:stable',
      );
    }
    expect(members('automations', 'automation.md'), {
      'factory-ready',
      'issue-mentioned',
    });
    for (final ready in [true, false]) {
      final name = ready ? 'factory-ready' : 'issue-mentioned';
      expect(metadata('automations/$name/automation.md')['triggers'], [
        {
          'provider': 'github',
          'event': ready ? 'issue_labeled' : 'issue_mentioned',
          'filter': {
            'repos': repos,
            'labels': [ready ? 'factory-ready' : 'factory:${config["alias"]}'],
            if (!ready) 'mentioned': ['warp', 'warp-factory'],
          },
        },
      ]);
    }
    final form = loadYaml(
      File('../../.github/ISSUE_TEMPLATE/factory.yml').readAsStringSync(),
    );
    expect(form['labels'] ?? [], isNot(contains('factory-ready')));
    expect(
      {
        for (final row in form['body'])
          if (row['validations']?['required'] == true) row['id'],
      },
      {'goal', 'acceptance'},
    );
  });

  test('all workers are bound and every role matches its stage', () {
    expect(flow['worker'], 'foreman');
    final names = members('workers', 'worker.md');
    expect(names, hasLength(16));
    expect(names, stages.values.map((s) => s['worker']).toSet());
    const roles = {
      'intake': 'FOREMAN',
      'spec': 'SPEC',
      'implement': 'IMPLEMENT',
      'review': 'REVIEW',
      'handoff': 'FOREMAN',
      'implement-flutter': 'CUSTOM',
      'implement-dart': 'CUSTOM',
    };
    for (final stage in stages.keys) {
      final worker = stages[stage]['worker'];
      final role = metadata('workers/$worker/worker.md')['workerRole'];
      expect(role, isIn(['CUSTOM', 'FOREMAN', 'IMPLEMENT', 'REVIEW', 'SPEC']));
      if (roles.containsKey(stage)) expect(role, roles[stage], reason: stage);
    }
    expect(
      metadata('workers/spec/skills/spec-format/SKILL.md')['name'],
      'spec-format',
    );
  });

  test('consultations and repairs cannot bypass approval or verification', () {
    expect(flow['start']['to'], 'intake');
    final expected = {
      'intake': ['end', ...builders, ...consult, 'spec'],
      'spec': ['spec', 'end', ...builders],
      'write-docs': ['spec', 'review'],
      'quality': ['diagnose', 'security', 'review'],
      'diagnose': ['handoff', ...builders],
      'security': ['review'],
      'review': ['spec', 'diagnose', 'release', 'handoff'],
      'release': ['handoff'],
      'handoff': ['end'],
      for (final (i, name) in consult.indexed)
        name: [...consult.skip(i + 1), 'spec'],
      for (final name in builders.skip(1)) name: ['spec', 'quality'],
    };
    expect(stages.keys, unorderedEquals(expected.keys));
    for (final stage in expected.keys) {
      final edges = stages[stage]['to'];
      if (edges == 'end') {
        expect(expected[stage], ['end']);
      } else {
        expect(
          [for (final edge in edges) edge['stage']],
          expected[stage],
          reason: stage,
        );
        for (final edge in edges)
          expect((edge['when'] as String).trim(), isNotEmpty);
      }
    }
    final spec = stages['spec'];
    final gate = spec['gates']['spec-review'] as Map;
    expect(gate.containsKey('when'), isFalse);
    expect(gate['prompt'], contains('full commit SHA'));
    for (final edge in spec['to'].skip(2))
      expect(edge['when'], contains('explicitly approves'));
    for (final edge in stages['intake']['to'].skip(1).take(4))
      expect(edge['when'], contains('already approved'));
    final review = stages['review'];
    expect(review['gates']['human-decision']['when'], isNotEmpty);
    expect(review['to'][2]['when'], contains('Accepted current head'));
    final diagnose = stages['diagnose'];
    expect(diagnose['prompt'], contains('repair-policy'));
    expect(diagnose['to'][0]['when'], contains('Blocked'));
    for (final edge in diagnose['to'].skip(1))
      expect(edge['when'], contains('remaining budget'));
    for (final name in ['repair-policy', 'evidence-policy'])
      expect(metadata('skills/$name/SKILL.md')['name'], name);
  });

  test('Flutter and Dart skills specify their evidence', () {
    for (final name in [
      'flutter-architecture',
      'flutter-widgets',
      'flutter-riverpod',
      'flutter-navigation',
      'flutter-animation',
      'flutter-performance',
      'flutter-testing',
      'flutter-accessibility',
      'flutter-firebase',
      'flutter-responsive',
      'dart-clean-code',
      'dart-concurrency',
      'dart-packages',
      'dart-cli',
    ]) {
      final path = 'skills/$name/SKILL.md';
      final header = metadata(path);
      expect(header['name'], name);
      expect(header['description'], isNotEmpty);
      expect(read(path), contains('## Evidence'));
    }
  });

  test('operator defaults and registered Dart package identity', () {
    final source = File('../../config/settings.yaml').readAsStringSync();
    expect(FactoryPolicy.parse(source).timeoutMinutes, 45);
    expect(profiles.containsKey('../other'), isFalse);
    final folder = Directory.systemTemp.createTempSync('dart-profile-');
    addTearDown(() => folder.deleteSync(recursive: true));
    File(p.join(folder.path, 'pubspec.yaml')).writeAsStringSync('name: demo\n');
    const profile = {'type': 'dart-package', 'name': 'demo'};
    expect(inspectCheckout(folder, profile)['type'], 'dart-package');
    expect(
      () => inspectCheckout(folder, {...profile, 'name': 'wrong'}),
      throwsFormatException,
    );
  });
}
