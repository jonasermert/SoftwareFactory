import 'dart:io';

import 'package:path/path.dart' as p;

/// Shared by native staging and ZIP verification. Adding a local checkout
/// override, profile or ignored file must never add it to the installer.
const windowsEngineResources = {
  'apps/factory_windows/pubspec.yaml',
  'campaigns/ci-observation.json',
  'campaigns/pilot-observation.json',
  'campaigns/regression-pilot.yaml',
  'config/github_ids.json',
  'config/projects.yaml',
  'config/reference-projects.json',
  'config/rehearsal.lock.json',
  'config/settings.yaml',
  'factory/automations/factory-ready/automation.md',
  'factory/automations/issue-mentioned/automation.md',
  'factory/factory.yaml',
  'factory/runners/linux-dart.yaml',
  'factory/runners/linux-flutter.yaml',
  'factory/runners/linux-python.yaml',
  'factory/skills/dart-clean-code/SKILL.md',
  'factory/skills/dart-cli/SKILL.md',
  'factory/skills/dart-concurrency/SKILL.md',
  'factory/skills/dart-packages/SKILL.md',
  'factory/skills/evidence-policy/SKILL.md',
  'factory/skills/flutter-accessibility/SKILL.md',
  'factory/skills/flutter-animation/SKILL.md',
  'factory/skills/flutter-architecture/SKILL.md',
  'factory/skills/flutter-firebase/SKILL.md',
  'factory/skills/flutter-navigation/SKILL.md',
  'factory/skills/flutter-performance/SKILL.md',
  'factory/skills/flutter-responsive/SKILL.md',
  'factory/skills/flutter-riverpod/SKILL.md',
  'factory/skills/flutter-testing/SKILL.md',
  'factory/skills/flutter-widgets/SKILL.md',
  'factory/skills/project-knowledge/SKILL.md',
  'factory/skills/project-routing/SKILL.md',
  'factory/skills/quality-checks/SKILL.md',
  'factory/skills/repair-policy/SKILL.md',
  'factory/skills/working-agreement/SKILL.md',
  'factory/workers/architect/worker.md',
  'factory/workers/backend/worker.md',
  'factory/workers/dart-builder/worker.md',
  'factory/workers/designer/worker.md',
  'factory/workers/diagnostician/worker.md',
  'factory/workers/flutter-builder/worker.md',
  'factory/workers/foreman/worker.md',
  'factory/workers/implementer/worker.md',
  'factory/workers/product/worker.md',
  'factory/workers/qa/worker.md',
  'factory/workers/release/worker.md',
  'factory/workers/researcher/worker.md',
  'factory/workers/reviewer/worker.md',
  'factory/workers/security/worker.md',
  'factory/workers/spec/skills/spec-format/SKILL.md',
  'factory/workers/spec/worker.md',
  'factory/workers/writer/worker.md',
};

final windowsResourceRoots = {
  for (final name in windowsEngineResources) name.split('/').first,
};

void copyWindowsResources(Directory checkout, Directory engine) {
  final root = checkout.resolveSymbolicLinksSync();
  for (final name in windowsResourceRoots) {
    if (FileSystemEntity.typeSync(
          p.join(engine.path, name),
          followLinks: false,
        ) !=
        FileSystemEntityType.notFound) {
      throw StateError('Resource destination already exists');
    }
  }
  final inputs = <String, File>{};
  for (final name in windowsEngineResources) {
    final path = p.joinAll([root, ...name.split('/')]);
    final file = File(path);
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
            FileSystemEntityType.file ||
        !p.equals(file.resolveSymbolicLinksSync(), path) ||
        file.lengthSync() == 0) {
      throw StateError('Missing, linked or empty Windows resource $name');
    }
    inputs[name] = file;
  }
  for (final entry in inputs.entries) {
    final target = File(p.joinAll([engine.path, ...entry.key.split('/')]));
    target.parent.createSync(recursive: true);
    entry.value.copySync(target.path);
  }
}
