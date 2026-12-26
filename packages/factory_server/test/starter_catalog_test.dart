import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const key = 'demoexpenses';
  const fields = {
    'Package': 'field_notes',
    'Organization': 'de.example',
    'Platforms': 'ios, android',
    'Features': '-',
  };
  final sample = starterTemplate(
    File('../../docs/examples/starter.json').readAsStringSync(),
  );
  final denied = throwsA(isA<Denied>());
  test(
    'starter options retain sorted platforms, empty features and named errors',
    () {
      final plan = starterPlan(fields, sample);
      expect(plan['platforms'], ['android', 'ios']);
      expect(plan['features'], isEmpty);
      expect(starterIds(plan)['ios'], 'de.example.fieldNotes');
      for (final e in {
        'Package': 'class',
        'Organization': 'de..x',
        'Features': 'other',
        'Platforms': 'web,web',
      }.entries) {
        expect(
          () => starterPlan({...fields, e.key: e.value}, sample),
          throwsA(
            isA<Denied>().having((e) => e.reason, 'reason', contains(e.key)),
          ),
        );
      }
      for (final files in [
        {'../a': 'x'},
        {'lib': 'a', 'lib/a': 'b'},
        {'NUL.txt': 'x'},
        {'a': 'a', 'A': 'b'},
      ]) {
        expect(
          () => starterTemplate(jsonEncode({...sample, 'files': files})),
          denied,
        );
      }
    },
  );
  late Directory state, root;
  late Dashboard app;
  late File template;
  File write(String relative, String body) {
    final f = File('${root.path}/$relative');
    f.parent.createSync(recursive: true);
    return f..writeAsStringSync(body);
  }

  Future<List> panel([
    String op = '',
    String ref = '',
    RowData values = const {},
    String project = key,
  ]) async {
    final result = await app.operations.handle(
      {
        'action': 'operations',
        'page': 'starters',
        'project': project,
        'op': op,
        'ref': ref,
        'fields': values,
      },
      () async => {'name': 'tester', 'sid': 1, 'role': 'admin', 'projects': []},
    );
    return result['cards'];
  }

  RowData button(List rows, String op) => rows
      .expand((r) => r['actions'] as List)
      .singleWhere((r) => r['op'] == op);
  Future<List> act(RowData action, [RowData values = const {}]) =>
      panel(action['op'], action['ref'], {...action['fixed'], ...values});
  group('registered template', () {
    setUp(() async {
      state = Directory.systemTemp.createTempSync('starter catalog ');
      addTearDown(() => state.delete(recursive: true));
      root = Directory('${state.path}/trusted')..createSync();
      Future<void> git(List<String> args) async {
        final result = await Process.run('git', [
          '-c',
          'user.name=Test',
          '-c',
          'user.email=test@example.invalid',
          ...args,
        ], workingDirectory: root.path);
        expect(result.exitCode, 0, reason: result.stderr);
      }

      await git(['init', '-q']);
      await git([
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/demoexpenses.git',
      ]);
      write(
        'pubspec.yaml',
        'name: demoexpenses\ndependencies: {flutter: {sdk: flutter}}\n',
      );
      await git(['add', '.']);
      await git(['commit', '-qm', 'Fixture']);
      File('${state.path}/checkouts.json')
          .writeAsStringSync(jsonEncode({key: root.path}));
      template = File('${state.path}/templates/$key/v1/template.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(sample));
      app = await Dashboard.open(
        Directory('../..'),
        state,
        desktopMode: true,
        dartFactory: true,
      );
      addTearDown(app.close);
    });
    test(
      'catalog isolates projects, preserves versions and skips directory links',
      () async {
        File('${template.parent.parent.path}/v2/template.json')
          ..createSync(recursive: true)
          ..writeAsStringSync(jsonEncode({...sample, 'version': '2.0.0'}));
        if (!Platform.isWindows)
          Link('${template.parent.parent.path}/foreign')
              .createSync(template.parent.path);
        expect(
          (await panel()).first['lines'].first,
          '2 Templates · ${Platform.isWindows ? 0 : 1} invalid or linked',
        );
        expect(await panel('', '', {}, 'softwarefactory'), hasLength(1));
      },
    );
    test('preview checks the selected project, preserves files and refuses stale plans', () async {
      final save = button(await panel(), 'options');
      final design = await act(save, fields);
      final diff = button(design, 'diff');
      final readme = write('README.md', 'original');
      Future<List> states() async {
        final data = jsonDecode((await act(diff)).last['export']);
        expect(data['project'], key);
        return [for (final file in data['files']) file['state']];
      }

      expect(await states(), ['Conflict', 'new']);
      expect(readme.readAsStringSync(), 'original');
      expect(Directory('${root.path}/lib').existsSync(), false);
      readme.writeAsStringSync('# field_notes\n\nOrganization · de.example\n');
      if (!Platform.isWindows) Link('${root.path}/lib').createSync(root.path);
      expect(await states(), [
        'identical',
        Platform.isWindows ? 'new' : 'locked',
      ]);
      await expectLater(act(diff, {'plan': 'stale'}), denied);
      await expectLater(act(save, {...fields, 'Package': 'return'}), denied);
      expect((await panel()).map((r) => r['title']), contains('field_notes'));
      template.writeAsStringSync(jsonEncode({...sample, 'version': '2.0.0'}));
      await expectLater(act(save, fields), denied);
      expect(
        (await panel()).map((r) => r['title']),
        isNot(contains('field_notes')),
      );
    });
    test('only exact active platform declarations collide', () async {
      final save = button(await panel(), 'options');
      final ids = button(await act(save, fields), 'ids');
      Future<RowData> inspect() async => jsonDecode(
        (await act(ids))
            .singleWhere((r) => r['title'] == 'Registry identifiers')['export'],
      );
      const android = 'applicationId = "de.example.field_notes"';
      const ios = 'PRODUCT_BUNDLE_IDENTIFIER = de.example.fieldNotes;';
      final gradle = write('android/app/build.gradle.kts', android);
      final apple = write('ios/Runner.xcodeproj/project.pbxproj', ios);
      expect(
        (await inspect())['collisions'],
        unorderedEquals([
          '$key · android · de.example.field_notes',
          '$key · ios · de.example.fieldNotes',
        ]),
      );
      apple.writeAsStringSync('// $ios');
      gradle.writeAsStringSync(
        '// $android\napplicationId = "de.example.field_notes_pro"',
      );
      final changed = await inspect();
      expect(changed['collisions'], isEmpty);
      expect(changed['unknown'], contains('$key · ios'));
      final dart = button(await act(save, {...fields, 'Package': key}), 'ids');
      expect(jsonEncode(await act(dart)), contains('$key · dart · $key'));
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
