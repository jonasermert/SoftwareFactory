import 'dart:convert';
import 'dart:io';

import 'package:factory_dashboard/desktop_engine.dart';
import 'package:factory_dashboard/main.dart';
import 'package:factory_dashboard/design.dart';
import 'package:factory_dashboard/handbook.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('links stay inside known GitHub routes', () {
    expect(
      allowedGithubLink(
        'https://github.com/jonasermert/softwarefactory/pull/50',
      ),
      isTrue,
    );
    expect(allowedGithubLink('https://github.com/other/demo/issues/2'), isTrue);
    expect(
      allowedGithubLink(
        'https://github.com/jonasermert/softwarefactory/blob/main/docs/handbook.md#L5-L7',
      ),
      isTrue,
    );
    for (final bad in [
      'https://github.com/other/demo/blob/feature/README.md#L1-L2',
      'file:///C:/Windows',
      'https://github.com/sample_apps/../issues/1',
      'https://github.com/other/demo/settings',
      'https://example.com/other/demo/issues/2',
      'https://github.com/other/demo/blob/main/docs/n8n.md',
      'https://github.com/jonasermert/softwarefactory/blob/main/docs/../n8n.md',
    ]) {
      expect(allowedGithubLink(bad), isFalse);
    }
  });
  test('every built-in guide links to a file in docs', () {
    for (final guide in guides)
      expect(
        File('../../docs/${guide.doc}.md').existsSync(),
        isTrue,
        reason: guide.doc,
      );
  });
  testWidgets('Windows setup uses the shared theme and confirms the password', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1360, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var created = false;
    await tester.pumpWidget(
      FactoryApp(
        desktopSetup: true,
        transport: (path, body) async {
          if (path == 'setup') {
            expect(jsonDecode(body)['name'], 'admin');
            created = true;
            return '{"sid":1}';
          }
          return created
              ? '{"projects":[],"agents":[],"tasks":[],"runs":[]}'
              : '{"error":"setup"}';
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('admin'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).scaffoldBackgroundColor,
      mist,
    );
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'langes-testpasswort');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(created, isFalse);
    await tester.enterText(fields.at(2), 'langes-testpasswort');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(created, isTrue);
    expect(find.text('Test history'), findsOneWidget);
  });
  for (final native in [true, false]) {
    final binary = Platform.environment['FACTORY_DART_BINARY'];
    if (native && binary == null) continue;
    test(
      'Dart adapter talks to real ${native ? "Dart" : "Python"} process with concurrent reads',
      () async {
        final dir = await Directory.systemTemp.createTemp();
        final process = await Process.start(
          native ? binary! : (Platform.isWindows ? 'python' : 'python3'),
          native ? ['desktop'] : ['-X', 'utf8', '-m', 'scripts.desktop'],
          workingDirectory: '../..',
          environment: {
            'FACTORY_LOCAL_SIGN_IN': '1',
            'FACTORY_STATE': dir.path,
          },
        );
        final engine = DesktopEngine(process);
        try {
          expect(
            jsonDecode(await engine.request('snapshot', ''))['error'],
            'setup',
          );
          final requests = await Future.wait([
            engine.request(
              'setup',
              jsonEncode({
                'name': 'admin',
                'password': 'Only in the test 123456',
              }),
            ),
            engine.request('snapshot', ''),
          ]);
          expect(jsonDecode(requests.first)['sid'], isNotNull);
          expect(jsonDecode(requests.last)['user']['name'], 'admin');
          if (native) {
            final automation = jsonDecode(
              await engine.request(
                'automation',
                jsonEncode({
                  'action': 'run',
                  'project': 'softwarefactory',
                  'job': 'agents',
                }),
              ),
            );
            expect(automation['desktop'], isTrue);
            expect(automation['connected'], isFalse);
            expect(automation['runs'].single['status'], 'ok');
            expect(automation['runs'].single['source'], 'Dashboard');
          }
          var ended = false;
          engine.onSessionEnd = () => ended = true;
          await engine.request('account', '{"action":"logout"}');
          expect(ended, isTrue);
        } finally {
          engine.close();
          await process.exitCode;
          await dir.delete(recursive: true);
        }
      },
      skip: !native && Platform.environment['FACTORY_ENGINE_TEST'] != '1',
    );
  }
}
