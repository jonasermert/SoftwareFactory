import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:factory_browser/editor.dart';
import 'package:factory_server/factory_server.dart';
import 'package:playwright_test/playwright_test.dart';
import 'package:shelf/shelf_io.dart' as shelf;

import 'flutter_browsers.dart';

void main() {
  final env = Platform.environment;
  final full = env['FACTORY_WEB_ACCEPTANCE'] == '1';
  final engines = full ? requiredBrowsers(env) : const {'chromium': ''};
  late Directory fixture;
  late File binary;
  late File links;
  const projects = {
    'demoexpenses': ('demoexpenses', 'demoexpenses'),
    'demobutton': ('demobutton', 'demo_button'),
  };

  setUpAll(() async {
    fixture = await Directory.systemTemp.createTemp('browser-terminal-');
    addTearDown(() => fixture.delete(recursive: true));
    binary = File('${fixture.path}/cli${Platform.isWindows ? '.exe' : ''}');
    final result = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      '../factory_server/test/fixtures/cli.dart',
      '-o',
      binary.path,
    ]);
    expect(result.exitCode, 0, reason: 'Compile isolated CLI fixture');
    final checkouts = <String, String>{};
    for (final entry in projects.entries) {
      final checkout = await Directory('${fixture.path}/${entry.key}').create();
      await File('${checkout.path}/pubspec.yaml').writeAsString(
        'name: ${entry.value.$2}\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      for (final arguments in [
        ['init', '-b', 'main'],
        [
          'remote',
          'add',
          'origin',
          'https://github.com/sample_apps/${entry.value.$1}.git',
        ],
        ['add', 'pubspec.yaml'],
        [
          '-c',
          'user.name=Fixture',
          '-c',
          'user.email=fixture@example.invalid',
          'commit',
          '-m',
          'Fixture',
        ],
      ]) {
        final git = await Process.run(
          'git',
          arguments,
          workingDirectory: checkout.path,
        );
        expect(git.exitCode, 0, reason: 'Create isolated repository');
      }
      checkouts[entry.key] = checkout.path;
    }
    links = await File('${fixture.path}/checkouts.json')
        .writeAsString(jsonEncode(checkouts));
  });

  for (final entry in engines.entries) {
    final engine = entry.key;
    test(
      '$engine · cancel a live terminal job and switch projects',
      () async {
        if ((env['FACTORY_GITHUB'] ?? '').isNotEmpty ||
            (env['FACTORY_WEB_CHECKOUTS'] ?? '').isNotEmpty) {
          fail('Use a clean fixture environment without external services');
        }
        final root = Directory('../..').absolute;
        final profile = await Directory('${fixture.path}/profile-$engine')
            .create();
        final app = await Dashboard.open(
          root,
          profile,
          web: Directory('${root.path}/apps/factory_dashboard/build/dart-web'),
          webCheckoutConfig: links,
          terminalEnvironment: {
            'FACTORY_CLI': binary.path,
            'FACTORY_CLI_SHA256': (await sha256.bind(binary.openRead()).first)
                .toString(),
          },
        );
        addTearDown(app.close);
        final rng = Random.secure();
        final password = base64Url.encode(
          List.generate(32, (_) => rng.nextInt(256)),
        );
        await app.access.bootstrap('admin', password);
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        shelf.serveRequests(server, app.handler(server.port));
        final origin = 'http://127.0.0.1:${server.port}';
        final driver = await Playwright.create();
        final type = switch (engine) {
          'firefox' => driver.firefox,
          'webkit' => driver.webkit,
          _ => driver.chromium,
        };
        final browser = await type.launch(executablePath: entry.value);
        addTearDown(browser.close);
        final context = await localContext(browser, origin);
        addTearDown(context.close);
        final page = await context.newPage();
        await page.setViewportSize(1360, 900);
        page.setDefaultTimeout(const Duration(seconds: 30));
        Locator button(String label) =>
            page.getByRole('button', name: label, exact: true);
        Locator visible(String label) =>
            page.getByText(label).or(page.getByLabel(label)).first;
        Future<Response> action(String op, [String? project]) =>
            page.waitForResponse(
              predicate: (r) {
                if (r.url() != '$origin/api/overview') return false;
                final details = r.request().postDataJSON();
                return details is Map &&
                    details['action'] == 'cli' &&
                    details['op'] == op &&
                    (project == null || details['project'] == project);
              },
            );

        await page.goto('/');
        await page.locator('flt-semantics-placeholder').dispatchEvent('click');
        for (final field in {
          'Username': 'admin',
          'Password': password,
        }.entries) {
          await page.getByRole('textbox', name: field.key, exact: true).click();
          final editor = page.locator('input[aria-label="${field.key}"]:focus');
          await fillEditor(field.value, editor.fill, editor.inputValue);
        }
        await button('Open dashboard').click();
        await button('Terminal').click();
        const first = 'demobutton', second = 'demoexpenses';
        await visible('Start-up ready').waitFor();
        await button(first).waitFor();
        await page
            .getByRole('textbox', name: 'CLI command', exact: true)
            .click();
        final command = page.locator(
          'input[aria-label="CLI command"]:focus,textarea[aria-label="CLI command"]:focus',
        );
        await command.waitFor(state: WaitForSelectorState.attached);
        await fillEditor('cli assets check', command.fill, command.inputValue);
        final (start, _) = await (
          action('start', first),
          button('Start').click(),
        ).wait;
        expect(start.status(), 200);
        final started = await start.json() as Map;
        expect(started['state'], 'running');
        expect(started['command'], 'cli assets check');
        await visible('Inspecting fixture assets').waitFor();
        expect(await visible('fixture-secret').count(), 0);
        final (cancel, _) = await (
          action('cancel', first),
          button('Cancel').click(),
        ).wait;
        expect(cancel.status(), 200);
        final outcome = await cancel.json() as Map;
        expect(cancel.request().postDataJSON()['id'], started['id']);
        expect(outcome['id'], started['id']);
        expect(outcome['state'], anyOf('running', 'cancelled'));
        expect(outcome['output'], contains('[redacted]'));
        expect(outcome['output'], isNot(contains('fixture-secret')));
        await visible('Cancelled').waitFor();
        await button(first).click();
        final (changed, _) = await (
          action('list', second),
          page.getByRole('menuitem', name: second, exact: true).click(),
        ).wait;
        expect(changed.status(), 200);
        final ready = await changed.json() as Map;
        expect(ready['readiness']['ready'], isTrue);
        expect(ready['jobs'], isEmpty);
        await button(second).waitFor();
        await visible('Inspecting fixture assets')
            .waitFor(state: WaitForSelectorState.detached);
        expect(await button('Cancel').count(), 0);
      },
      skip: full ? false : 'Requires compiled Flutter and an installed browser',
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }
}
