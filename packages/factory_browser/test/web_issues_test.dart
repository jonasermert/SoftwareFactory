import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:factory_browser/fixtures.dart' show OfflinePreview;
import 'package:factory_browser/editor.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:playwright_test/playwright_test.dart';
import 'package:shelf/shelf_io.dart' as io;

import 'web_browsers.dart';

void main() {
  final env = Platform.environment;
  final full = env['FACTORY_WEB_ACCEPTANCE'] == '1';
  final engines = full ? requiredBrowsers(env) : const {'chromium': ''};
  for (final entry in engines.entries) {
    final engine = entry.key;
    test(
      '$engine · GitHub preview, local import and scoped viewer',
      () async {
        if ((env['FACTORY_GITHUB'] ?? '').isNotEmpty ||
            (env['FACTORY_WEB_CHECKOUTS'] ?? '').isNotEmpty) {
          fail('Only the offline GitHub fixture is permitted');
        }
        final root = Directory('../..').absolute;
        final folder = await Directory.systemTemp.createTemp('issue-browser-');
        addTearDown(() => folder.delete(recursive: true));
        final app = await Dashboard.open(
          root,
          folder,
          web: Directory(
            p.join(root.path, 'apps', 'factory_dashboard', 'build', 'dart-web'),
          ),
          gitHubView: OfflinePreview(),
        );
        addTearDown(app.close);
        const project = 'softwarefactory';
        const repository = 'jonasermert/softwarefactory';
        const actor = {'name': 'admin', 'role': 'admin'};
        final random = Random.secure();
        String secret() =>
            base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
        final password = secret(), viewerPassword = secret();
        await app.access.bootstrap('admin', password);
        final admin = await app.access.login({
          'name': 'admin',
          'password': password,
        });
        try {
          await app.access.account(admin.token, '${admin.sid}', {
            'action': 'create',
            'name': 'reader',
            'role': 'viewer',
            'projects': [project],
            'password': viewerPassword,
            'enabled': true,
          });
        } finally {
          await app.access.account(admin.token, '${admin.sid}', {
            'action': 'logout',
          });
        }
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        io.serveRequests(server, app.handler(server.port));
        final origin = 'http://127.0.0.1:${server.port}';
        final driver = await Playwright.create();
        final type = switch (engine) {
          'firefox' => driver.firefox,
          'webkit' => driver.webkit,
          _ => driver.chromium,
        };
        final browser = await type.launch(executablePath: entry.value);
        addTearDown(browser.close);
        final imports = <Map>[];
        Future<Page> signIn(String user, String secret) async {
          final context = await localContext(browser, origin);
          addTearDown(context.close);
          final page = await context.newPage();
          await page.setViewportSize(1440, 1500);
          page.setDefaultTimeout(const Duration(seconds: 25));
          page.onRequest.listen((request) {
            if (request.url() != '$origin/api/github') return;
            final payload = request.postDataJSON() as Map;
            if (payload['action'] != null) imports.add(payload);
          });
          await page.goto('/');
          for (final field in {'Username': user, 'Password': secret}.entries) {
            await page.getByRole('textbox', name: field.key).click();
            final input = page.locator('input:focus,textarea:focus');
            await fillEditor(field.value, input.fill, input.inputValue);
          }
          await page.getByRole('button', name: 'Open dashboard').click();
          await page.getByRole('button', name: 'Open board').waitFor();
          return page;
        }

        Locator button(Page p, String label) =>
            p.getByRole('button', name: label, exact: true);
        Locator text(Page p, String label) =>
            p.getByText(label).or(p.locator('[aria-label*="$label"]')).first;
        Future<void> issues(Page page) async {
          await button(page, 'GitHub').click();
          await page.getByRole('checkbox', name: 'Issues 2').click();
          await text(page, 'Test order 78').waitFor();
          await text(page, 'Test order 79').waitFor();
        }

        final author = await signIn('admin', password);
        await author
            .getByRole('button', name: RegExp(r'^All projects \('))
            .click();
        await author.getByRole('textbox', name: 'Find project').click();
        final editor = author.locator('input:focus,textarea:focus');
        await fillEditor(project, editor.fill, editor.inputValue);
        await text(author, repository).click();
        await button(author, project).waitFor();
        await issues(author);
        await button(author, 'Taking on a task · #79').waitFor();
        await author
            .getByRole('textbox', name: 'Title, #Nr. or SHA', exact: true)
            .click();
        await fillEditor('#78', editor.fill, editor.inputValue);
        await expectLocator(text(author, 'Test order 79')).toHaveCount(0);
        final take = button(author, 'Taking on a task · #78');
        await take.click();
        await text(author, 'GitHub remains unchanged.').waitFor();
        await button(author, '$repository #78 ↗').waitFor();
        await button(author, 'Cancel').click();
        await take.waitFor();
        expect(imports, isEmpty);
        expect((await app.board.read(actor))['tasks'], isEmpty);

        await take.click();
        final (reply, _) = await (
          author.waitForResponse(
            predicate: (r) =>
                r.url() == '$origin/api/github' &&
                r.request().postDataJSON()['action'] == 'importIssue',
          ),
          button(author, 'Create task').click(),
        ).wait;
        expect(reply.status(), 200);
        expect((await reply.json())['taskId'], 1);
        expect(imports.single, {
          'action': 'importIssue',
          'project': project,
          'confirm': true,
          'number': 78,
          'repositoryId': 1000000001,
          'title': 'Test order 78',
        });
        const source = 'Source · $repository #78 ↗';
        await author
            .getByRole('alertdialog')
            .getByRole('button', name: source, exact: true)
            .waitFor();
        await button(author, 'Cancel').click();
        final saved = await app.board.read(actor);
        final card = (saved['tasks'] as List).single;
        expect(card['issue']['number'], 78);
        expect(card['title'], 'Test order 78');
        await issues(author);
        await button(author, 'Task #1 Open').click();
        await author
            .getByRole('alertdialog')
            .getByRole('button', name: source, exact: true)
            .waitFor();
        await button(author, 'Cancel').click();

        final reader = await signIn('reader', viewerPassword);
        await issues(reader);
        await expectLocator(
          reader.getByRole('button', name: RegExp('^Taking on a task')),
        ).toHaveCount(0);
        await button(reader, 'Task #1 Open').click();
        await reader
            .getByRole('alertdialog')
            .getByRole('button', name: source, exact: true)
            .waitFor();
        await text(reader, 'Comments and progress').waitFor();
        await expectLocator(button(reader, 'Save')).toHaveCount(0);
        await button(reader, 'Close').click();
        expect(imports, hasLength(1));
        expect(await app.board.read(actor), saved);
      },
      skip: full
          ? false
          : 'Requires compiled dashboard and an installed browser',
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}
