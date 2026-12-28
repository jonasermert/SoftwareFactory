import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:factory_browser/editor.dart';
import 'package:factory_server/factory_server.dart';
import 'package:playwright_test/playwright_test.dart';
import 'package:shelf/shelf_io.dart' as shelf;

import 'flutter_browsers.dart';

void main() {
  final env = Platform.environment;
  final full = env['FACTORY_WEB_ACCEPTANCE'] == '1';
  final engines = full ? requiredBrowsers(env) : const {'chromium': ''};
  for (final entry in engines.entries) {
    final engine = entry.key;
    test(
      '$engine · scoped run history and report downloads',
      () async {
        if ([
          'FACTORY_GITHUB',
          'FACTORY_WEB_CHECKOUTS',
        ].any((name) => (env[name] ?? '').isNotEmpty)) {
          fail('Use a clean fixture environment without external services');
        }
        final root = Directory('../..').absolute;
        final profile = await Directory.systemTemp.createTemp(
          'browser-reports-',
        );
        addTearDown(() => profile.delete(recursive: true));
        final runs = await Directory('${profile.path}/runs').create();
        const selected = 'softwarefactory', other = 'demoexpenses';
        final clock = DateTime.now().toUtc();
        for (final (index, (project, head, coverage)) in [
          (selected, 'a', 75),
          (other, 'b', 97),
          (selected, 'c', 60),
        ].indexed) {
          await File('${runs.path}/$index.json').writeAsString(
            jsonEncode({
              'project': project,
              'status': 'passed',
              'recordedAt': clock
                  .subtract(Duration(minutes: index + 1))
                  .toIso8601String(),
              'head': head * 40,
              'coverage': {'covered': coverage, 'total': 100, 'minimum': 50},
            }),
          );
        }
        final app = await Dashboard.open(
          root,
          profile,
          web: Directory('${root.path}/apps/factory_dashboard/build/dart-web'),
        );
        addTearDown(app.close);
        final fixture = await app.snapshotFor(const {
          'name': 'admin',
          'role': 'admin',
        });
        expect(fixture['runs'], hasLength(3));
        final random = Random.secure();
        final password = base64Url.encode(
          List.generate(32, (_) => random.nextInt(256)),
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
        page.setDefaultTimeout(const Duration(seconds: 25));
        Locator button(String label) =>
            page.getByRole('button', name: label, exact: true);
        Locator text(String label) => page
            .getByText(label, exact: true)
            .or(page.locator('[aria-label*="$label"]'))
            .first;
        Future<void> go(String label) async {
          await button(label).click();
          await page.getByRole('heading', name: label, exact: true).waitFor();
        }

        Future<String> download(String label, String name) async {
          final (file, _) = await (
            page.waitForDownload(),
            button(label).click(),
          ).wait;
          // WebKit reports the name only once the download has finished.
          expect(await file.failure(), isNull);
          expect(file.suggestedFilename(), name);
          return File((await file.path())!).readAsString();
        }

        await page.goto('/', waitUntil: WaitUntilState.domcontentloaded);
        final semantics = page.locator('flt-semantics-placeholder');
        await semantics.waitFor(state: WaitForSelectorState.attached);
        await semantics.dispatchEvent('click');
        for (final (label, value) in [
          ('Username', 'admin'),
          ('Password', password),
        ]) {
          await page.getByRole('textbox', name: label, exact: true).click();
          final field = page.locator('input[aria-label="$label"]:focus');
          await field.waitFor(state: WaitForSelectorState.attached);
          await fillEditor(value, field.fill, field.inputValue);
        }
        await button('Open dashboard').click();
        await page
            .getByRole('heading', name: RegExp('^Your projects'))
            .waitFor();
        await go('Runs');
        await text('3 OF 3 RUNS').waitFor();
        await page
            .getByRole('button', name: RegExp(r'^All projects \('))
            .click();
        final dialog = page.getByRole('dialog');
        final search = dialog.getByRole(
          'textbox',
          name: 'Find project',
          exact: true,
        );
        await search.click();
        final input = page.locator('input[aria-label="Find project"]:focus');
        await input.waitFor(state: WaitForSelectorState.attached);
        await fillEditor('Software Factory', input.fill, input.inputValue);
        await dialog
            .getByRole(
              'button',
              name: RegExp(r'^softwarefactory\s+jonasermert/softwarefactory$'),
            )
            .waitFor();
        await input.press('Enter');
        await dialog.waitFor(state: WaitForSelectorState.detached);
        await text('2 OF 2 RUNS').waitFor();
        await text(
          '+15.0 percentage points since the previous run (${"c" * 12})',
        ).waitFor();
        expect(await text(other).count(), 0);

        final (reply, _) = await (
          page.waitForResponse(
            predicate: (r) => r.url() == '$origin/api/analytics',
          ),
          go('Analysis'),
        ).wait;
        expect(reply.status(), 200);
        final data = await reply.json() as Map;
        expect(data['report']['project'], selected);
        expect(data['report']['total']['runs'], 2);
        expect((data['report']['projects'] as Map).keys, [selected]);
        expect(await download('CSV', 'factory-analytics.csv'), data['csv']);

        expect(
          jsonDecode(await download('JSON', 'factory-analytics.json')),
          data['report'],
        );

        await go('Runs');
        await button(selected).click();
        await dialog
            .getByRole('button', name: 'All projects', exact: true)
            .click();
        await text('3 OF 3 RUNS').waitFor();
        await text(other).waitFor();
      },
      skip: full ? false : 'Requires compiled Flutter and an installed browser',
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }
}
