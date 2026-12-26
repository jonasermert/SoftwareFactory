import 'dart:io';
import 'dart:convert';

import 'package:factory_browser/compatibility.dart';
import 'package:factory_core/desktop_probe.dart';
import 'package:playwright_test/playwright_test.dart';

// Creation clocks differ across independent profiles. All other fields,
// including revision, event order and the full checklist, must agree.
List _tasks(Map snapshot) => [
  for (final task in snapshot['tasks'])
    {
      ...task as Map,
      'events': [
        for (final event in task['events'])
          {...event as Map}..remove('created'),
      ],
    },
];

void main() {
  final binary = Platform.environment['DART_TEST_DESKTOP_BINARY'];
  final engine = Platform.environment['FACTORY_BROWSER'];
  test(
    'React writes and desktop snapshots agree across conflicts and restart',
    () async {
      final root = Directory('../..').absolute;
      final profile = await Directory.systemTemp.createTemp(
        'desktop comparison ',
      );
      addTearDown(() => profile.delete(recursive: true));
      final driver = await Playwright.create();
      final selected = switch (engine) {
        'firefox' => driver.firefox,
        'webkit' => driver.webkit,
        'chromium' => driver.chromium,
        _ => throw const FormatException('Unknown browser'),
      };
      final browser = await selected.launch(
        executablePath: Platform.environment[engine!.toUpperCase()],
      );
      addTearDown(browser.close);
      await withCompatibilityBoard(root, (port) async {
        final origin = 'http://127.0.0.1:$port';
        final context = await browser.newContext(
          baseURL: origin,
          serviceWorkers: 'block',
        );
        addTearDown(context.close);
        await context.routeWebSocket('**/*', (route) => route.close());
        await context.route('**/*', (route) async {
          final uri = Uri.parse(route.request().url());
          if (uri.scheme == 'http' && uri.origin == origin) {
            await route.continue_();
          } else {
            await route.abort();
          }
        });
        final page = await context.newPage();
        page.setDefaultTimeout(const Duration(seconds: 15));
        Locator button(String label) =>
            page.getByRole('button', name: label, exact: true);
        await page.goto('/');
        await page.getByLabel('Username').fill('admin');
        await page.getByLabel('Password').fill('test-only-password');
        await button('Open dashboard').click();
        await page.getByRole('navigation').getByText('Tasks').click();
        await button('New task').click();
        const title = 'Prüfung – こんにちは';
        await page.getByPlaceholder('Title').fill(title);
        await button('Add checklist item').click();
        await page.getByPlaceholder('Checklist item').fill('Mobile');

        Future<DesktopProbe> start() =>
            DesktopProbe.launch([binary!, 'desktop'], profile, root: root);
        final pipe = await start();
        const user = {'name': 'admin', 'password': 'disposable-test-only'};
        late List expected, views;
        void compare(Map snapshot) {
          expect(_tasks(snapshot), expected);
          expect(snapshot['views'], views);
        }

        try {
          await pipe.expectStatus('snapshot', 401);
          await pipe.call('setup', user);
          Future<Map> edit(Future<void> Function() act, {int count = 1}) async {
            final response = page.waitForResponse(
              predicate: (r) =>
                  r.url() == '$origin/api/tasks' &&
                  r.request().method() == 'POST',
            );
            await act();
            final web = await response;
            expect(web.status(), 200);
            final input = jsonDecode(web.request().postData()!) as Map;
            final reply = await pipe.call('tasks', input);
            final saved = await web.json() as Map;
            expected = _tasks(saved);
            views = saved['views'] as List;
            expect(expected, hasLength(count));
            compare(reply);
            return input;
          }

          await edit(() => button('Save').click());
          final stale = await edit(() => page.getByLabel('Mobile').click());
          await edit(() async {
            await page.getByLabel('Status', exact: true).selectOption('doing');
          });
          await button(title).click();
          await page.getByPlaceholder('Comments').fill('Übergabe');
          await edit(() => button('Commentary').click());
          await button('History · 1').waitFor();
          await edit(() => button('Archiving').click());
          expect(expected.single['archived'], true);
          await button('Archive').click();
          await edit(() => button('Recovery').click());
          expect(expected.single['archived'], false);
          expect(expected.single['state'], 'doing');
          expect(expected.single['revision'], 6);
          Future<void> reject(Map input, int status) async {
            final refused = await page.request.post(
              '$origin/api/tasks',
              data: input,
              headers: {'origin': origin, 'content-type': 'application/json'},
            );
            expect(refused.status(), status);
            expect(
              await pipe.expectStatus('tasks', status, input),
              await refused.json(),
            );
            final current = await page.request.get('$origin/api/snapshot');
            compare(await current.json());
            compare(await pipe.call('snapshot'));
          }

          await reject(stale, 409);
          // Retain a graph across the restart, including a card in progress
          // that became blocked again when its prerequisite reopened.
          final first = expected.single['id'];
          const second = 'Dependent · Prüfung';
          await button('Archive').click();
          await button('New task').click();
          await page.getByPlaceholder('Title').fill(second);
          await page.getByLabel('Adding condition').selectOption('$first');
          await edit(() => button('Save').click(), count: 2);
          Map task(String name) =>
              expected.singleWhere((t) => t['title'] == name);
          final dependent = task(second)['id'];
          expect(task(title)['successors'], [dependent]);
          expect(task(title)['archiveLocked'], isTrue);
          expect(task(second)['blockers'], [first]);
          Future<void> refusedChange(String name, Map patch) => reject({
            'id': task(name)['id'],
            'revision': task(name)['revision'],
            'patch': patch,
          }, 400);
          await refusedChange(second, {'state': 'doing'});
          await refusedChange(title, {'archived': true});
          await refusedChange(title, {
            'dependsOn': [dependent],
          });
          Future<void> move(String name, String state) async {
            await edit(() async {
              await page
                  .locator('article')
                  .filter(has: button(name))
                  .getByLabel('Status')
                  .selectOption(state);
            }, count: 2);
            expect(task(name)['state'], state);
          }

          await move(title, 'done');
          expect(task(second)['blocked'], isFalse);
          await move(second, 'doing');
          await move(title, 'todo');
          expect(task(second)['state'], 'doing');
          expect(task(second)['blockers'], [first]);
          await refusedChange(second, {'state': 'done'});

          // A personal startup filter should recover exactly the task whose
          // predecessor was reopened, even across a browser and engine restart.
          await page.getByLabel('Sorting').selectOption('due');
          await button('Blocked').click();
          await expectLocator(button(title)).toHaveCount(0);
          await button(second).waitFor();
          await page.getByText('Managing views').click();
          await page.getByLabel('View name').fill('Meine Blockaden');
          final saved = await edit(
            () => button('Newly save').click(),
            count: 2,
          );
          expect(saved['action'], 'saveView');
          expect(saved['filters']['blocked'], isTrue);
          expect(saved['filters']['sort'], 'due');
          final startup = await edit(
            () => button('As a start view').click(),
            count: 2,
          );
          expect(startup, {
            'action': 'defaultView',
            'view': views.single['id'],
            'revision': 1,
          });
          expect(views.single['startup'], isTrue);
          await page.getByLabel('View name').fill('Übergabe · 東京');
          final rename = await edit(
            () => button('Save changes').click(),
            count: 2,
          );
          expect(rename['revision'], 2);
          expect(views.single['revision'], 3);
          expect(views.single['filters'], saved['filters']);
          await reject({...rename, 'name': 'Stale revision'}, 409);
          await reject({
            'action': 'deleteView',
            'view': rename['view'],
            'revision': 1,
          }, 409);
        } finally {
          await pipe.close();
        }
        final reopened = await start();
        try {
          await reopened.expectStatus('snapshot', 401);
          await reopened.call('login', user);
          compare(await reopened.call('snapshot'));
          await page.reload();
          final opened = page.waitForResponse(
            predicate: (r) =>
                r.url() == '$origin/api/tasks' &&
                r.request().method() == 'POST',
          );
          await page.getByRole('navigation').getByText('Tasks').click();
          final response = await opened;
          expect(response.status(), 200);
          final request = response.request().postDataJSON() as Map;
          expect(request, {'action': 'openView', 'view': views.single['id']});
          compare(await response.json());
          compare(await reopened.call('tasks', request));
          await expectLocator(page.getByLabel('Personal view'))
              .toContainText('★ Übergabe · 東京');
          await expectLocator(page.getByLabel('Sorting')).toHaveValue('due');
          await expectLocator(button('Blocked'))
              .toHaveAttribute('aria-pressed', 'true');
          await expectLocator(button(title)).toHaveCount(0);
          await button('Dependent · Prüfung').waitFor();
          await button('Reset').click();
          await button(title).waitFor();
        } finally {
          await reopened.close();
        }
      });
    },
    skip: binary == null || engine == null
        ? 'Set DART_TEST_DESKTOP_BINARY and FACTORY_BROWSER with the built React reference'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
