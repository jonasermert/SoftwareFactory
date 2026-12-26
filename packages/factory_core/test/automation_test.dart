import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  test(
    'registered profiles match both triggers, workers and routing skill',
    () {
      expect(synchronizeRouting(Directory('../..')), isEmpty);
    },
  );
  test('preview before write, idempotency and malformed trigger rollback', () {
    final root = Directory.systemTemp.createTempSync('routing-');
    addTearDown(() => root.delete(recursive: true));
    for (final path in [
      'config/projects.yaml',
      'config/settings.yaml',
      'factory/factory.yaml',
      'factory/automations/factory-ready/automation.md',
      'factory/automations/issue-mentioned/automation.md',
    ]) {
      final file = File('${root.path}/$path');
      file.parent.createSync(recursive: true);
      File('../../$path').copySync(file.path);
    }
    final catalog = File('${root.path}/config/projects.yaml');
    catalog.writeAsStringSync(
      catalog.readAsStringSync().replaceFirst(
        'jonasermert/softwarefactory',
        'sample_apps/Updated',
      ),
    );
    final changed = synchronizeRouting(root);
    expect(changed, hasLength(4));
    expect(synchronizeRouting(root, write: true), changed);
    expect(synchronizeRouting(root), isEmpty);
    for (final relative in changed) {
      expect(
        File('${root.path}/$relative').readAsStringSync(),
        contains('Updated'),
      );
    }
    final trigger = factoryResource(
      root,
      'automations/issue-mentioned/automation.md',
    );
    trigger.writeAsStringSync('bad trigger');
    catalog.writeAsStringSync(
      catalog.readAsStringSync().replaceFirst(
        'sample_apps/Updated',
        'sample_apps/Changed',
      ),
    );
    expect(() => synchronizeRouting(root, write: true), throwsFormatException);
    expect(
      factoryResource(root, 'factory.yaml').readAsStringSync(),
      contains('Updated'),
    );
    expect(() => factoryResource(root, '../escape'), throwsFormatException);
  });
  test('two label setup passes never overwrite an existing label', () async {
    const repo = 'jonasermert/softwarefactory';
    final labels = ['FACTORY-READY'];
    Future<String> fake(List<String> args) async {
      expect(args, contains(repo));
      if (args[1] == 'list') return labels.join('\r\n');
      expect(args[1], 'create');
      expect(args, isNot(contains('--force')));
      labels.add(args[2]);
      return '';
    }

    await setupLabels(repo, execute: fake);
    await setupLabels(repo, execute: fake);
    expect(labels, ['FACTORY-READY', 'factory:SoftwareFactory']);
    await expectLater(
      setupLabels('other/../owner', execute: fake),
      throwsFormatException,
    );
  });
}
