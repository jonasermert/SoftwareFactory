import 'dart:io';

import 'package:factory_dashboard/desktop_host.dart';
import 'package:factory_dashboard/desktop_runtime.dart';
import 'package:factory_dashboard/storage_panel.dart';
import 'package:factory_windows/desktop_start.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late Directory app;
  String join(List<String> parts) => parts.join(Platform.pathSeparator);
  DesktopStart read({Map<String, String> more = const {}, bool dart = true}) =>
      DesktopStart.read({'LOCALAPPDATA': root.path, ...more}, app, dart: dart);
  final blocked = throwsA(
    isA<StartProblem>().having(
      (problem) => problem.message,
      'message',
      contains('selected-folder.txt'),
    ),
  );

  setUp(() {
    root = Directory.systemTemp.createTempSync('windows start ä ');
    app = Directory(join([root.path, 'App folder']))..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  void choose(String text) =>
      File(join([root.path, 'SoftwareFactory-Dart', 'selected-folder.txt']))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);

  test('the first start uses the default folder and the bundled engine', () {
    final start = read();
    expect(start.state, join([root.path, 'SoftwareFactory-Dart']));
    expect(start.fixed, isFalse);
    expect(
      start.engine.path,
      join([app.path, 'engine', 'bin', 'factory_server.exe']),
    );
    expect(start.arguments, ['desktop']);
    expect(start.environment('D:\\Data'), {
      'FACTORY_STATE': 'D:\\Data',
      'FACTORY_ROOT': join([app.path, 'engine']),
    });
    // Reading must not create anything on disk.
    expect(root.listSync(), hasLength(1));
  });

  test('older bundles keep their own profile and engine', () {
    final start = read(dart: false);
    expect(start.state, join([root.path, 'SoftwareFactory']));
    expect(start.engine.path, join([app.path, 'engine', 'FactoryEngine.exe']));
    expect(start.arguments, isEmpty);
    expect(start.environment('x'), {'FACTORY_STATE': 'x', 'PYTHONUTF8': '1'});
  });

  test('a selected folder opens again and a missing one is never replaced', () {
    final selected = Directory(join([root.path, 'Meine Daten']))..createSync();
    choose('${selected.path}\r\n');
    expect(read().state, selected.path);
    selected.deleteSync();
    expect(read, blocked);
    choose('  ');
    expect(read, blocked);
    // A fixed folder wins, even over a broken selection.
    final fixed = read(more: {'FACTORY_STATE': 'E:\\Fixed'});
    expect(fixed.state, 'E:\\Fixed');
    expect(fixed.fixed, isTrue);
  });

  test('a missing Windows profile is explained', () {
    expect(
      () => DesktopStart.read({}, app, dart: true),
      throwsA(isA<StartProblem>()),
    );
  });

  Future<void> pump(WidgetTester t, DesktopRuntime runtime) => t.pumpWidget(
    DesktopHost(
      runtime: runtime,
      files: DesktopFiles(
        pickDatabase: () async => null,
        pickDirectory: null,
        selectDirectory: (_) async {},
      ),
    ),
  );
  Future<void> waitFor(WidgetTester t, bool Function() done) async {
    final watch = Stopwatch()..start();
    while (!done() && watch.elapsed < const Duration(seconds: 15)) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump(const Duration(milliseconds: 25));
    }
    expect(done(), isTrue);
  }

  testWidgets('a missing engine shows the folder in place of an empty window', (
    t,
  ) async {
    final start = read();
    final runtime = start.runtime();
    addTearDown(runtime.dispose);
    await pump(t, runtime);
    await t.runAsync(runtime.start);
    await t.pump();
    expect(runtime.failed, isTrue);
    expect(find.text(start.state), findsOneWidget);
  });

  final binary = Platform.environment['FACTORY_DART_BINARY'];
  testWidgets(
    'the window opens on the real engine and closing it ends the process',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1360, 860);
      addTearDown(t.view.reset);
      final start = read(more: {'FACTORY_LOCAL_SIGN_IN': '1'});
      Directory(start.state).createSync();
      late Process child;
      final runtime = DesktopRuntime(
        (folder) async => child = await Process.start(
          File(binary!).absolute.path,
          start.arguments,
          workingDirectory: '../..',
          environment: {
            ...start.environment(folder),
            'FACTORY_ROOT': Directory('../..').absolute.path,
          },
        ),
        start.state,
      );
      await pump(t, runtime);
      await t.runAsync(runtime.start);
      await waitFor(t, () => runtime.engine != null);
      await t.pump();
      expect(find.byType(DesktopHost), findsOneWidget);
      expect(runtime.failed, isFalse);
      await t.pumpWidget(const SizedBox());
      runtime.dispose();
      final code = await t.runAsync(
        () => child.exitCode.timeout(const Duration(seconds: 10)),
      );
      expect(code, 0);
      expect(File(join([start.state, 'board.sqlite3'])).existsSync(), isTrue);
    },
    skip: binary == null,
  );
}
