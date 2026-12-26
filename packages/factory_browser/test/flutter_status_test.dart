import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:playwright/playwright.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';

import 'flutter_browsers.dart';

String fixture(String at) {
  final today = DateTime.parse(at).millisecondsSinceEpoch ~/ 1000;
  return jsonEncode({
    'at': at,
    'stored': true,
    'components': {'api': true, 'board': false, 'scheduler': null},
    'history': {
      'api': {
        '2026-12-19': [1, 1],
        '2026-12-18': [2, 3],
        '2026-12-01': [0, 1],
        '2026-01-01': [0, 1000],
      },
    },
    'bulletins': [
      {
        'component': 'board',
        'stage': 'Observation',
        'published': 'Fixed {0} · Überprüfung',
      },
    ],
    'incidents': [
      {'component': 'api', 'start': today - 100, 'end': today - 5},
      {'component': 'board', 'start': today - 800000, 'end': null},
      {'component': 'api', 'start': today - 900000, 'end': today - 800000},
    ],
  });
}

void main() {
  final full = Platform.environment['FACTORY_WEB_ACCEPTANCE'] == '1';
  final selected = full
      ? requiredBrowsers(Platform.environment)
      : {'chromium': Platform.environment['FACTORY_PROBE_CHROMIUM']};
  for (final entry in selected.entries) {
    test(
      '${entry.key} · public status at 320px',
      () async {
        if ((Platform.environment['FACTORY_GITHUB'] ?? '').isNotEmpty ||
            (Platform.environment['FACTORY_WEB_CHECKOUTS'] ?? '').isNotEmpty) {
          fail('Use a clean fixture environment without external services');
        }
        final root = Directory('../..').absolute;
        final folder = await Directory.systemTemp.createTemp('public-status-');
        addTearDown(() => folder.delete(recursive: true));
        final app = await Dashboard.open(
          root,
          folder,
          web: Directory('../../apps/factory_dashboard/build/dart-web')
              .absolute,
          dartFactory: true,
        );
        addTearDown(app.close);
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        io.serveRequests(server, app.handler(server.port));
        final origin = 'http://127.0.0.1:${server.port}';
        final driver = await Playwright.create();
        final type = switch (entry.key) {
          'chromium' => driver.chromium,
          'firefox' => driver.firefox,
          'webkit' => driver.webkit,
          _ => throw ArgumentError(entry.key),
        };
        final browser = await type.launch(executablePath: entry.value);
        addTearDown(browser.close);
        final context = await browser.newContext(
          viewport: (width: 320, height: 780),
          serviceWorkers: 'block',
        );
        addTearDown(context.close);
        final requests = <String>[];
        var offline = false, corrupt = false;
        var at = '2026-12-19T13:00:00Z';
        await context.routeWebSocket('**/*', (route) => route.close());
        await context.route('**/*', (route) async {
          final url = Uri.parse(route.request().url());
          if (!url.isScheme('http') || url.origin != origin)
            return route.abort();
          if (url.path.startsWith('/api/')) {
            requests.add(url.path);
            if (offline || url.path != '/api/status') return route.abort();
            final body = jsonDecode(fixture(at));
            if (corrupt) body['history']['api']['2026-12-19'] = [2, 1];
            return route.fulfill(json: body);
          }
          await route.continue_();
        });
        final page = await context.newPage();
        await page.goto('$origin/status');
        final semantics = page.locator('flt-semantics-placeholder');
        await semantics.waitFor(state: WaitForSelectorState.attached);
        await semantics.dispatchEvent('click');
        await page
            .getByRole('heading', name: 'System status', exact: true, level: 1)
            .waitFor();
        await page
            .getByRole('heading', name: 'Factory API', exact: true, level: 3)
            .waitFor();
        final strip = page.getByRole(
          'group',
          name: 'Factory API · Daily Values',
        );
        final days = strip.getByRole('button');
        await days.nth(89).waitFor(state: WaitForSelectorState.attached);
        expect(await days.count(), 90);
        await page
            .locator('[aria-label*="60.00 %"]')
            .first
            .waitFor(
              state: WaitForSelectorState.attached,
              timeout: const Duration(seconds: 5),
            );
        await page
            .getByRole('checkbox', name: '7 Days')
            .click(timeout: const Duration(seconds: 4));
        await days
            .nth(7)
            .waitFor(
              state: WaitForSelectorState.detached,
              timeout: const Duration(seconds: 4),
            );
        expect(await days.count(), 7);
        await page
            .locator('[aria-label*="75.00 %"]')
            .first
            .waitFor(
              state: WaitForSelectorState.attached,
              timeout: const Duration(seconds: 5),
            );
        final selectedDay = strip.locator('[aria-current="true"]');
        Future<void> expectDay(int day) async {
          await strip
              .locator('[aria-current="true"]:has-text("2026-12-$day")')
              .waitFor(
                state: WaitForSelectorState.attached,
                timeout: const Duration(seconds: 4),
              );
          expect(await selectedDay.count(), 1);
        }

        await days.last.click(timeout: const Duration(seconds: 4));
        await expectDay(19);
        for (final (key, day) in [
          ('ArrowLeft', 18),
          ('Home', 13),
          ('ArrowLeft', 13),
          ('ArrowRight', 14),
          ('End', 19),
        ]) {
          await page.keyboard.press(key);
          await expectDay(day);
        }
        // End must leave the strip visible and focused. Firefox can otherwise
        // scroll the page away before Tab reaches the date selector.
        const short = Duration(seconds: 6);
        final date = page.getByRole(
          'button',
          name: 'Factory API · Date 2026-12-19',
          exact: true,
        );
        await date.waitFor(
          state: WaitForSelectorState.attached,
          timeout: short,
        );
        await page.keyboard.press('Tab');
        await page
            .locator('[role="button"]:focus:has-text("Factory API · Date")')
            .waitFor(state: WaitForSelectorState.attached, timeout: short);
        await page.keyboard.press('Enter');
        await page
            .getByRole('menuitem', name: '2026-12-16', exact: true)
            .click(timeout: short);
        await expectDay(16);
        await page
            .getByRole(
              'button',
              name: 'Factory API · Date 2026-12-16',
              exact: true,
            )
            .waitFor(state: WaitForSelectorState.attached, timeout: short);
        await strip
            .locator('[aria-current="true"]:has-text("No measurement")')
            .waitFor(state: WaitForSelectorState.attached, timeout: short);
        await page.keyboard.press('Tab');
        await page.keyboard.press('Home');
        await page
            .getByRole('group', name: 'Task database · Daily Values')
            .locator('[aria-current="true"]:has-text("2026-12-13")')
            .waitFor(state: WaitForSelectorState.attached, timeout: short);
        await expectDay(16);
        await page.mouse.move(160, 600);
        await page.mouse.wheel(0, 2300);
        final open = page.getByText('Task database · Open');
        await open.waitFor(timeout: const Duration(seconds: 5));
        await page
            .getByRole('heading', name: 'Defect course', exact: true, level: 2)
            .waitFor(timeout: short);
        await page
            .getByText('Task database · Observation')
            .waitFor(timeout: short);
        await page.getByText('Fixed {0} · Überprüfung').waitFor(timeout: short);
        final resolved = page.getByText('Factory API · Resolved');
        expect(await resolved.count(), 1);
        final filter = page.getByRole('checkbox', name: 'Open only');
        await filter.click(timeout: const Duration(seconds: 4));
        await resolved.waitFor(
          state: WaitForSelectorState.detached,
          timeout: const Duration(seconds: 4),
        );
        expect(await open.count(), 1);
        await page
            .getByRole('button', name: RegExp('Component.*All components'))
            .click(timeout: short);
        await page
            .getByRole('menuitem', name: 'Factory API', exact: true)
            .click(timeout: short);
        final empty = page.getByText('No disturbances in the covered period.');
        await empty.waitFor(timeout: short);
        expect(await open.count(), 0);
        await filter.click(timeout: short);
        await resolved.waitFor(timeout: short);
        expect(await open.count(), 0);
        expect(await empty.count(), 0);
        expect(
          await page.evaluate(
            '() => document.documentElement.scrollWidth <= 320',
          ),
          isTrue,
        );
        // A bookmark from the old dashboard must never start a private session.
        final beforeHash = requests.length;
        await page.goto('$origin/#/status');
        await semantics.waitFor(state: WaitForSelectorState.attached);
        await semantics.dispatchEvent('click');
        final revision = page.getByText(RegExp('Revision .*2026-12-19'));
        await revision.waitFor(timeout: const Duration(seconds: 8));
        expect(requests.length, greaterThan(beforeHash));
        final refresh = page.getByRole('button', name: 'Refresh status');
        corrupt = true;
        at = '2026-12-19T13:01:00+00:00';
        await refresh.click(timeout: short);
        await page
            .getByText(RegExp('Last known state .*2026-12-19 13:00'))
            .waitFor(timeout: short);
        await page
            .locator('[aria-label*="60.00 %"]')
            .first
            .waitFor(state: WaitForSelectorState.attached, timeout: short);
        corrupt = false;
        await refresh.click(timeout: short);
        await page
            .getByText(RegExp('Revision .*2026-12-19 13:01'))
            .waitFor(timeout: short);
        offline = true;
        await refresh.click(timeout: const Duration(seconds: 5));
        await page
            .getByText(RegExp('Last known state .*2026-12-19 13:01'))
            .waitFor(timeout: const Duration(seconds: 8));
        await page
            .locator('[aria-label*="60.00 %"]')
            .first
            .waitFor(
              state: WaitForSelectorState.attached,
              timeout: const Duration(seconds: 5),
            );
        final beforeLanguage = requests.length;
        await page.getByRole('button', name: 'Deutsch').click(timeout: short);
        await page
            .getByText('Systemstatus', exact: true)
            .waitFor(timeout: short);
        await page.mouse.move(160, 600);
        await page.mouse.wheel(0, 2300);
        await page
            .getByText('Aufgabendatenbank · Beobachtung')
            .waitFor(timeout: short);
        await page.getByText('Fixed {0} · Überprüfung').waitFor(timeout: short);
        expect(requests.length, beforeLanguage);
        expect(requests, everyElement('/api/status'));
        expect(requests, isNotEmpty);
      },
      skip: entry.value == null,
      timeout: const Timeout(Duration(minutes: 1)),
    );
  }
}
