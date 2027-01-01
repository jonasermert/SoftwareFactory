part of '../../factory_server.dart';

Future<RowData> _sdkRehearsal(
  Directory root,
  Directory sdk, {
  required bool offline,
}) async {
  final flutter = File(
    p.join(sdk.path, 'bin', Platform.isWindows ? 'flutter.bat' : 'flutter'),
  );
  final dart = File(
    p.join(
      sdk.path,
      'bin',
      'cache',
      'dart-sdk',
      'bin',
      Platform.isWindows ? 'dart.exe' : 'dart',
    ),
  );
  _allowed(flutter.existsSync() && dart.existsSync());
  final steps = <RowData>[];
  Future<RowData> invoke(
    Directory cwd,
    File tool,
    List<String> args, [
    List<RowData>? log,
  ]) async {
    final result = await _labCommand(tool, args, cwd, 420);
    _allowed(
      result['exit'] == 0,
      '${p.basename(tool.path)} ${args.first} failed in ${p.basename(cwd.path)}',
    );
    (log ?? steps).add({
      'step': args.first,
      'code': result['exit'],
      'outputSha256': result['logSha256'],
    });
    return result['sdk'];
  }

  final version = await invoke(root, flutter, ['--version', '--machine']);
  final app = Directory(p.join(root.path, 'field_notes'));
  _allowed(!app.existsSync());
  await invoke(root, flutter, [
    'create',
    '--no-pub',
    '--empty',
    '--platforms=web,windows',
    'field_notes',
  ]);
  await _starterInventory(app);
  _installNotes(app, {
    'package': 'field_notes',
    'features': ['offline'],
  });
  await invoke(app, flutter, ['pub', 'get', if (offline) '--offline']);
  const tests = ['test', '--no-pub', '--reporter', 'expanded'];
  await invoke(app, flutter, tests);
  final changes = await generateFeature(app, 'archive', apply: true);
  _allowed(changes['written'].length == 5 && changes['conflicts'].isEmpty);
  final router = File(p.join(app.path, 'lib', 'app.dart'));
  const anchor = 'late final GoRouter router = GoRouter(routes: [';
  const action = "appBar: AppBar(title: const Text('Notes')),";
  final text = router.readAsStringSync();
  _allowed(
    anchor.allMatches(text).length == 1 && action.allMatches(text).length == 1,
  );
  router.writeAsStringSync(
    "import 'features/archive/page.dart';\n" +
        text
            .replaceFirst(
              anchor,
              "$anchor\n    GoRoute(path: '/archive', builder: (_, _) => const ArchivePage()),",
            )
            .replaceFirst(
              action,
              """appBar: AppBar(title: const Text('Notes'), actions: [
          IconButton(tooltip: 'Archive', onPressed: () => context.push('/archive'),
                     icon: const Icon(Icons.archive)),
        ]),""",
            ),
  );
  _starterWrite(app, 'test/archive_route_test.dart', utf8.encode(_archiveTest));
  final spec = loadYaml(
    File(p.join(app.path, 'pubspec.yaml')).readAsStringSync(),
  );
  if (spec['dependencies'].containsKey('material_ui')) {
    for (final file in _dartSources(app)) {
      file.writeAsStringSync(
        file.readAsStringSync().replaceAll(
          'package:flutter/material.dart',
          'package:material_ui/material_ui.dart',
        ),
      );
    }
  }
  await invoke(app, dart, ['format', 'lib', 'test']);
  await invoke(app, flutter, ['analyze', '--no-pub', '--no-fatal-infos']);
  await invoke(app, flutter, tests);

  final common = Directory(p.join(root.path, 'common'));
  Directory(p.join(common.path, 'lib')).createSync(recursive: true);
  final consumers = <String, List<RowData>>{'orders': [], 'receipts': []};
  for (final version in [1, 2]) {
    File(p.join(common.path, 'pubspec.yaml')).writeAsStringSync(
      'name: common\nversion: $version.0.0\nenvironment:\n  sdk: ^3.0.0\n',
    );
    final fn = version == 1 ? 'total' : 'sumCents';
    File(p.join(common.path, 'lib', 'common.dart'))
        .writeAsStringSync('int $fn(int a, int b) => a + b;\n');
    for (final client in consumers.keys) {
      final dir = Directory(p.join(root.path, client))..createSync();
      final source = File(p.join(dir.path, 'main.dart'));
      final amount = client == 'orders' ? 12 : 25;
      if (version == 1) {
        File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync(
          'name: $client\nenvironment:\n  sdk: ^3.0.0\ndependencies:\n  common:\n    path: ../common\n',
        );
        source.writeAsStringSync(
          "import 'package:common/common.dart';\nvoid main() { if (total(10, $amount) != ${10 + amount}) throw StateError('sum'); }\n",
        );
      } else {
        source.writeAsStringSync(
          source.readAsStringSync().replaceAll('total(', 'sumCents('),
        );
      }
      final log = consumers[client]!;
      await invoke(dir, dart, ['pub', 'get', '--offline'], log);
      final lock = loadYaml(
        File(p.join(dir.path, 'pubspec.lock')).readAsStringSync(),
      );
      _allowed(lock['packages']['common']['version'] == '$version.0.0');
      await invoke(dir, dart, ['analyze', '--fatal-infos', '.'], log);
      await invoke(dir, dart, ['main.dart'], log);
    }
  }
  return {
    'flutter': version['frameworkVersion'],
    'dart': version['dartSdkVersion'],
    'revision': version['frameworkRevision'],
    'steps': steps,
    'migration': {
      'versions': ['1.0.0', '2.0.0'],
      'consumers': consumers,
    },
  };
}

Iterable<File> _dartSources(Directory app) sync* {
  for (final name in ['lib', 'test']) {
    final dir = Directory(p.join(app.path, name));
    _allowed(_unlinked(dir));
    for (final entry in dir.listSync(recursive: true, followLinks: false)) {
      _allowed(_unlinked(entry));
      if (entry is File && entry.path.endsWith('.dart')) yield entry;
    }
  }
}

const _archiveTest = r'''import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:field_notes/app.dart';
import 'package:field_notes/features/archive/page.dart';

void main() {
  testWidgets('open archive from existing notes and return', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: NotesApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Archive'));
    await tester.pumpAndSettle();
    expect(find.byType(ArchivePage), findsOneWidget);
    Navigator.of(tester.element(find.byType(ArchivePage))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Open note'), findsOneWidget);
  });
}
''';
