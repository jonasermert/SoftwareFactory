import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:factory_browser/compatibility.dart' show createBrowserCheckout;
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:playwright/playwright.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';

import 'flutter_browsers.dart';

void main() {
  final engines = Platform.environment['FACTORY_WEB_ACCEPTANCE'] == '1'
      ? requiredBrowsers(Platform.environment).keys
      : const ['chromium', 'firefox', 'webkit'];
  final enabled = engines
      .where(
        (name) => Platform.environment.containsKey(
          'FACTORY_PROBE_${name.toUpperCase()}',
        ),
      )
      .toList();
  test(
    'live dashboard transport, conditional snapshots and concurrent writes',
    () async {
      if ((Platform.environment['FACTORY_GITHUB'] ?? '').isNotEmpty ||
          (Platform.environment['FACTORY_WEB_CHECKOUTS'] ?? '').isNotEmpty) {
        fail('Use a clean fixture environment without external services');
      }
      final root = Directory('../..').absolute;
      final folder = await Directory.systemTemp.createTemp(
        'browser-transport-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final build = Directory(p.join(folder.path, 'web'))..createSync();
      File(p.join(build.path, 'index.html')).writeAsStringSync(
        '<!doctype html><body><script src="/transport.js"></script></body>',
      );
      final compile = await Process.run(Platform.resolvedExecutable, [
        'compile',
        'js',
        'test/fixtures/transport_roundtrip.dart',
        '-o',
        p.join(build.path, 'transport.js'),
      ], workingDirectory: p.join(root.path, 'apps', 'factory_dashboard'));
      expect(compile.exitCode, 0, reason: '${compile.stdout}${compile.stderr}');
      final driver = await Playwright.create();
      final checkout = await createBrowserCheckout(folder);
      for (final engine in enabled) {
        final reports = Directory(p.join(folder.path, engine, 'runs'))
          ..createSync(recursive: true);
        for (final project in ['softwarefactory', 'demobutton']) {
          File(p.join(reports.path, '$project.json')).writeAsStringSync(
            jsonEncode({
              'project': project,
              'head': 'a' * 40,
              'recordedAt': DateTime.now().toUtc().toIso8601String(),
              'status': 'passed',
              'steps': [
                {'status': 'passed', 'seconds': 2},
              ],
              'advice': 'private',
            }),
          );
        }
        final app = await Dashboard.open(
          root,
          Directory(p.join(folder.path, engine)),
          web: build,
          webCheckoutConfig: checkout,
          dartFactory: true,
        );
        try {
          final random = Random.secure();
          final password = base64Url.encode(
            List.generate(32, (_) => random.nextInt(256)),
          );
          await app.access.bootstrap('tester', password);
          final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          try {
            final api = app.handler(server.port);
            final log = <(String, int, bool, bool)>[];
            final held = Completer<void>();
            final resume = Completer<void>();
            var signedIn = 0;
            io.serveRequests(server, (request) async {
              final path = request.url.path;
              if (signedIn == 2 && path == 'api/account') {
                await held.future.timeout(const Duration(seconds: 8));
              }
              final response = await api(request);
              if (request.url.path.startsWith('api/')) {
                log.add((
                  request.url.path,
                  response.statusCode,
                  request.headers.containsKey('x-factory-session'),
                  request.headers.containsKey('if-none-match'),
                ));
              }
              if (response.statusCode == 200) {
                if (path == 'api/login') signedIn++;
                if (path == 'api/monitor' && signedIn == 3) resume.complete();
                if (path == 'api/snapshot' &&
                    signedIn == 2 &&
                    !held.isCompleted) {
                  held.complete();
                  await resume.future.timeout(const Duration(seconds: 9));
                }
              }
              return response;
            });
            final origin = 'http://127.0.0.1:${server.port}';
            final type = switch (engine) {
              'chromium' => driver.chromium,
              'firefox' => driver.firefox,
              _ => driver.webkit,
            };
            final browser = await type.launch(
              executablePath:
                  Platform.environment['FACTORY_PROBE_${engine.toUpperCase()}'],
            );
            try {
              final context = await browser.newContext(serviceWorkers: 'block');
              await context.route('**/*', (route) async {
                if (route.request().url().startsWith('$origin/')) {
                  await route.continue_();
                } else {
                  await route.abort();
                }
              });
              final page = await context.newPage();
              await page.goto('$origin/#$password');
              await page
                  .locator('#csv,body[data-result]')
                  .waitFor(state: WaitForSelectorState.attached);
              expect(
                await page.locator('body').getAttribute('data-result'),
                isNull,
                reason: '$engine $log',
              );
              final pending = page.waitForDownload();
              await page.locator('#csv').click();
              final file = await pending;
              final contents = await File((await file.path())!).readAsString();
              expect(await file.failure(), isNull);
              expect(file.suggestedFilename(), 'factory-analytics.csv');
              expect(contents, startsWith('unit,project,asOf,group,key,'));
              expect(contents, contains(',projects,softwarefactory,1,'));
              expect(contents, contains(',2.0,\r\n'));
              expect(contents, isNot(contains('demobutton')));
              expect(contents, isNot(contains('private')));
              final result = page.locator('body[data-result]');
              await result.waitFor(state: WaitForSelectorState.attached);
              expect(
                await result.getAttribute('data-result'),
                'passed',
                reason: '$engine $log',
              );
              expect(log.take(9).toList(), [
                ('api/login', 200, false, false),
                ('api/snapshot', 200, true, false),
                ('api/snapshot', 304, true, true),
                ('api/tasks', 200, true, false),
                ('api/snapshot', 304, true, true),
                ('api/tasks', 200, false, false),
                ('api/tasks', 409, true, false),
                ('api/snapshot', 200, true, true),
                ('api/snapshot', 304, true, true),
              ]);
              expect(log.skip(log.length - 20).toList(), [
                ('api/snapshot', 401, false, false),
                ('api/login', 200, false, false),
                ('api/snapshot', 200, true, false),
                ('api/account', 200, true, false),
                ('api/login', 200, false, false),
                ('api/monitor', 200, true, false),
                ('api/snapshot', 200, true, false),
                ('api/snapshot', 304, true, true),
                ('api/overview', 200, true, false),
                ('api/account', 200, true, false),
                ('api/account', 200, true, false),
                ('api/login', 200, false, false),
                for (final _ in ['spec', 'review']) ...[
                  ('api/overview', 200, true, false),
                  ('api/overview', 400, true, false),
                  ('api/overview', 200, true, false),
                ],
                ('api/overview', 200, true, false),
                ('api/account', 200, true, false),
              ]);
              print('$engine · ${log.length} responses');
            } finally {
              await browser.close();
            }
          } finally {
            await server.close(force: true);
          }
        } finally {
          await app.close();
        }
      }
    },
    skip: enabled.isEmpty
        ? 'Set FACTORY_PROBE_CHROMIUM, FACTORY_PROBE_FIREFOX or FACTORY_PROBE_WEBKIT'
        : false,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
