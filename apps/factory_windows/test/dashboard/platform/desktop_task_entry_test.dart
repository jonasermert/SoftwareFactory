import 'dart:convert';
import 'dart:io';

import 'package:factory_windows/dashboard/platform/desktop_host.dart';
import 'package:factory_windows/dashboard/platform/desktop_runtime.dart';
import 'package:factory_windows/dashboard/setup/storage_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('desktop launch accepts only a canonical local task argument', () {
    expect(desktopTaskEntry(['--task', '/tasks/42']), Uri.parse('/tasks/42'));
    for (final args in <List<String>>[
      [],
      ['--task'],
      ['/tasks/42'],
      ['--task', '/tasks/42', '--other'],
      ['--task', 'https://example.invalid/tasks/42'],
      ['--task', '//example.invalid/tasks/42'],
      ['--task', '/tasks/%34%32'],
      ['--task', '/tasks/42?profile=other'],
      ['--task', '/tasks/42#editor'],
    ]) {
      expect(desktopTaskEntry(args), isNull, reason: args.join(' '));
    }
  });

  void wide(WidgetTester t) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 940);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  final editor = find.byKey(const ValueKey('task-title'));

  final binary = Platform.environment['FACTORY_DART_BINARY'];
  testWidgets(
    'a second desktop engine opens a task only after its own sign-in',
    (t) async {
      wide(t);
      final profile = Directory.systemTemp.createTempSync('desktop-entry-');
      final children = <Process>[];
      DesktopRuntime runtime() => DesktopRuntime((folder) async {
        final child = await Process.start(
          File(binary!).absolute.path,
          const ['desktop'],
          workingDirectory: '../..',
          environment: {'FACTORY_LOCAL_SIGN_IN': '1', 'FACTORY_STATE': folder},
        );
        children.add(child);
        return child;
      }, profile.path);
      final first = runtime(), second = runtime();
      addTearDown(() async {
        first.dispose();
        second.dispose();
        for (final child in children) {
          await child.exitCode.timeout(const Duration(seconds: 10));
        }
        await profile.delete(recursive: true);
      });
      const password = 'Only in this desktop navigation fixture';
      const title = 'Open this approved fixture task';
      final id = await t.runAsync(() async {
        await first.start();
        final engine = first.engine!;
        await engine.request(
          'setup',
          jsonEncode({'name': 'admin', 'password': password}),
        );
        final updated = jsonDecode(
          await engine.request(
            'tasks',
            jsonEncode({'project': 'softwarefactory', 'title': title}),
          ),
        );
        await second.start();
        expect(
          jsonDecode(await second.engine!.request('snapshot', ''))['error'],
          'login',
        );
        return updated['tasks'].single['id'] as int;
      });
      expect(id, isNotNull);
      await t.pumpWidget(
        DesktopHost(
          runtime: second,
          initialUri: desktopTaskEntry(['--task', '/tasks/$id']),
          files: DesktopFiles(
            pickDatabase: () async => null,
            pickDirectory: () async => null,
            selectDirectory: (_) async {},
          ),
        ),
      );

      Future<void> waitFor(Finder finder) async {
        final deadline = Stopwatch()..start();
        while (finder.evaluate().isEmpty &&
            deadline.elapsed < const Duration(seconds: 15)) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await t.pump(const Duration(milliseconds: 25));
        }
        expect(finder, findsOneWidget);
        await t.pumpAndSettle();
      }

      Future<void> signIn() async {
        await waitFor(find.text('Sign in'));
        expect(editor, findsNothing);
        expect(find.text(title, skipOffstage: false), findsNothing);
        await t.enterText(find.byType(TextField).first, 'admin');
        await t.enterText(find.byType(TextField).last, password);
        await t.tap(find.text('Open dashboard'));
      }

      await signIn();
      await waitFor(editor);
      expect(t.widget<TextFormField>(editor).initialValue, title);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('My account'));
      await waitFor(find.byTooltip('Sign out'));
      await t.tap(find.byTooltip('Sign out'));
      await signIn();
      await waitFor(find.text('Open board'));
      expect(editor, findsNothing);
      await t.runAsync(() async {
        final board = jsonDecode(await first.engine!.request('snapshot', ''));
        expect(board['tasks'].single['id'], id);
      });
    },
    skip: binary == null,
  );
}
