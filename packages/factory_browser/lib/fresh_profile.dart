import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:playwright/playwright.dart';
import 'package:shelf/shelf_io.dart' as io;

import 'editor.dart';

part 'src/flutter_tasks.dart';
part 'src/flutter_planning.dart';
part 'src/flutter_exports.dart';
part 'src/flutter_account.dart';

/// Use a disposable profile and a credential valid only for this process.
/// Never accept an outside URL, port, account or password.
Future<Map<String, dynamic>> freshProfile(
  Directory root,
  Directory build, {
  String? executable,
  String engine = 'chromium',
  bool checkBoard = false,
  bool checkViews = false,
  bool checkAdmin = false,
}) async {
  if (checkViews && (checkAdmin || checkBoard)) {
    throw ArgumentError('The private view rehearsal needs its own board');
  }
  final tasks = checkBoard || checkAdmin;
  if (!File(p.join(build.path, 'index.html')).existsSync())
    throw const FormatException('Missing dashboard build');
  final temp = await Directory.systemTemp.createTemp('browser-training-');
  try {
    final folder = Directory(p.join(temp.path, 'profile'));
    await seedTrainingBoard(root, folder);
    final app = await Dashboard.open(root, folder, web: build);
    try {
      final random = Random.secure();
      final password = base64Url.encode(
        List.generate(32, (_) => random.nextInt(256)),
      );
      await app.access.bootstrap('admin', password);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      try {
        io.serveRequests(server, app.handler(server.port));
        final origin = 'http://127.0.0.1:${server.port}';
        final driver = await Playwright.create();
        final type = switch (engine) {
          'chromium' => driver.chromium,
          'firefox' => driver.firefox,
          'webkit' => driver.webkit,
          _ => throw ArgumentError.value(engine),
        };
        final browser = await type.launch(executablePath: executable);
        try {
          if (checkAdmin) await _publicRoutes(browser, origin);
          for (final width in [if (!checkViews) 390, 1360]) {
            final context = await browser.newContext(
              viewport: (width: width, height: 850),
              hasTouch: tasks && width == 390,
              serviceWorkers: 'block',
            );
            final requests = <String>[];
            try {
              if ((await context.cookies()).isNotEmpty)
                throw StateError('Expected empty browser profile');
              await context.routeWebSocket('**/*', (route) => route.close());
              await context.route('**/*', (route) async {
                final url = Uri.tryParse(route.request().url());
                if (url != null &&
                    url.scheme == 'http' &&
                    url.authority == '127.0.0.1:${server.port}') {
                  await route.continue_();
                } else {
                  await route.abort();
                }
              });
              final page = await context.newPage().timeout(
                const Duration(seconds: 30),
              );
              page.setDefaultTimeout(const Duration(seconds: 20));
              page.onResponse.listen((reply) {
                final path = Uri.tryParse(reply.url())?.path;
                if (const [
                  '/api/login',
                  '/api/snapshot',
                  '/api/overview',
                ].contains(path)) {
                  requests.add('$path ${reply.status()}');
                }
              });
              await page.goto(
                origin,
                waitUntil: WaitUntilState.domcontentloaded,
              );
              final semantics = page.locator('flt-semantics-placeholder');
              await semantics.waitFor(state: WaitForSelectorState.attached);
              await semantics.dispatchEvent('click');
              for (final (label, value) in [
                ('Username', 'admin'),
                ('Password', password),
              ]) {
                await page.getByRole('textbox', name: label).click();
                final editor = page.locator(
                  'input[aria-label="$label"]:focus,textarea[aria-label="$label"]:focus',
                );
                await editor.waitFor(state: WaitForSelectorState.attached);
                try {
                  await fillEditor(value, editor.fill, editor.inputValue);
                } on StateError {
                  stderr.writeln('Flutter editor check failed for $label');
                  rethrow;
                }
              }
              await page.getByRole('button', name: 'Open dashboard').click();
              await page
                  .locator('[aria-label*="Set up Software Factory"]')
                  .first
                  .waitFor();
              if (checkAdmin && width == 1360) {
                await _analyticsDownloads(page);
                await _planning(page);
              }
              if (checkViews) {
                await _planning(page, keepClosed: true);
                // Include a real plan outside the viewer's project scope.
                await app.db.write(
                  () => app.board.change(
                    {
                      'action': 'saveMilestone',
                      'project': 'demobooks',
                      'goal': 'Private library plan',
                      'start': '2028-04-01',
                      'end': '2028-04-02',
                      'cards': [],
                      'milestone': null,
                      'token': null,
                    },
                    const {'name': 'admin', 'role': 'admin'},
                  ),
                );
              }
              if (tasks && width == 1360) await _desktopTasks(page, origin);
              // Check presence only. Never read or log credential values.
              final forms = page.locator('form input[type="password"]');
              if (await forms.count() != 0) {
                throw StateError('Stale login form after authentication');
              }
              await page.getByRole('button', name: 'Check setup').click();
              await page
                  .locator('[aria-label*="Task database"]')
                  .first
                  .waitFor();
              await page.locator('[aria-label*="File export"]').first.waitFor();
              if (checkAdmin && width == 390) await _setupDownload(page);
              if (checkAdmin && width == 1360)
                await _adminChecks(page, root, temp);
              if ((await context.cookies()).isEmpty)
                throw StateError('Expected authenticated session');
              if ((checkAdmin || checkViews) && width == 1360) {
                await _viewer(page, origin, checkViews: checkViews);
              }
              if (tasks && width == 390) {
                await _mobileTasks(page);
                await page.getByRole('button', name: 'My account').click();
                await page
                    .getByRole('button', name: 'Sign out', exact: true)
                    .first
                    .click();
                await page
                    .getByRole('button', name: 'Open dashboard')
                    .waitFor();
                if (await forms.count() != 0) {
                  throw StateError('Stale login form after sign-out');
                }
              }
            } catch (_) {
              stderr.writeln(
                'Profile width $width, API replies ${requests.join(', ')}',
              );
              rethrow;
            } finally {
              await context.close();
            }
          }
          return {
            'version': (await browser.version()).split('/').last,
            'freshContexts': checkViews ? 1 : 2,
            if (checkViews) 'personalFilters': true,
            if (tasks) ...{
              'mobileTasks': true,
              'taskDependencies': true,
              'concurrentEdit': true,
              'activityRead': true,
            },
            if (checkAdmin) ...{
              'backupAndImport': true,
              'publicStatus': true,
              'loginFormCleared': true,
              'analyticsDownloads': true,
              'diagnosticCodes': true,
              'terminalReadiness': true,
            },
            if (checkViews || checkAdmin) ...{
              'scopedViewer': true,
              'profileRejection': true,
              'sprintTransfer': true,
              'closedStartupView': true,
            },
          };
        } finally {
          await browser.close();
        }
      } finally {
        await server.close(force: true);
      }
    } finally {
      await app.close();
    }
  } finally {
    await temp.delete(recursive: true);
  }
}

// Only on a disposable board. This uses a recorded stale report and never
// synthesizes release evidence or modifies an operator's profile.
Future<void> _adminChecks(Page page, Directory root, Directory temp) async {
  Future<void> click(String name) =>
      (name == 'Backups' || name == 'Acceptance'
              ? page.locator('[aria-label="$name"]')
              : page.getByRole('button', name: name))
          .first
          .click();
  Future<void> see(String name) =>
      page.getByLabel(name).or(page.getByText(name)).first.waitFor();
  Future<Response> overview(String action) => page.waitForResponse(
    predicate: (r) =>
        Uri.parse(r.url()).path == '/api/overview' &&
        r.request().postDataJSON()['action'] == action,
  );
  await click('Backups');
  await see('Board backups');
  final (saved, _) = await (
    overview('createBackup'),
    click('Creating a secure'),
  ).wait;
  final inventory = await saved.json();
  final fileName = inventory['created'] as String;
  final item = (inventory['backups'] as List).singleWhere(
    (row) => row['file'] == fileName,
  );
  if (saved.status() != 200 ||
      item['eligible'] != true ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(item['sha256'])) {
    throw StateError('Expected a verified manual backup');
  }
  await see('Backup created · $fileName');
  await see('SHA-256 ${item["sha256"]}');
  await click('Prepare trial');
  final (trial, _) = await (
    overview('probeBackup'),
    click('Starting the sample'),
  ).wait;
  final request = trial.request().postDataJSON();
  final report = (await trial.json())['report'];
  if (trial.status() != 200 ||
      [request, report].any(
        (row) => row['file'] != fileName || row['sha256'] != item['sha256'],
      )) {
    throw StateError('Backup rehearsal did not match the created file');
  }
  await see('Trial passed');
  await click('Acceptance');
  await see('Local web acceptance');
  await page.setInterceptFileChooser(true);
  final file = File(p.join(temp.path, 'report.json'));
  Future<void> upload(String contents) async {
    await file.writeAsString(contents, flush: true);
    final selected = page.waitForFileChooser();
    await click('Import report');
    await (await selected).setFiles(file.path);
  }

  await upload('x' * 32769);
  await see('Import failed');
  final fixture = jsonDecode(
    await File(p.join(root.path, 'docs', 'contracts', 'acceptance.json'))
        .readAsString(),
  );
  await upload(jsonEncode(fixture['web']['report']));
  await see('Stale');
  final readiness = page.waitForResponse(
    predicate: (response) {
      if (Uri.parse(response.url()).path != '/api/overview') return false;
      final request = response.request().postDataJSON();
      return request is Map &&
          request['action'] == 'cli' &&
          request['op'] == 'list';
    },
  );
  await page.getByRole('button', name: 'Terminal', exact: true).click();
  final response = await readiness;
  final data = await response.json();
  if (response.status() != 200 ||
      data['configured'] != false ||
      data['readiness']['ready'] != false ||
      (data['projects'] as List).isNotEmpty) {
    throw StateError('Unexpected terminal capabilities on an empty profile');
  }
  await page.getByRole('textbox', name: 'CLI command').waitFor();
}

// Public links must not allocate an authenticated Board underneath the status
// page. Capture requests at the context boundary, including failed requests.
Future<void> _publicRoutes(Browser browser, String origin) async {
  for (final path in ['/status', '/#/status']) {
    final context = await browser.newContext(
      viewport: (width: 390, height: 850),
      serviceWorkers: 'block',
    );
    final calls = <String>[];
    var unavailable = false;
    try {
      await context.routeWebSocket('**/*', (route) => route.close());
      await context.route('**/*', (route) async {
        final uri = Uri.tryParse(route.request().url());
        if (uri == null ||
            uri.scheme != 'http' ||
            uri.authority != Uri.parse(origin).authority) {
          await route.abort();
          return;
        }
        if (uri.path.startsWith('/api/')) {
          calls.add(uri.path);
          if (unavailable || uri.path != '/api/status') {
            await route.abort();
            return;
          }
        }
        await route.continue_();
      });
      final page = await context.newPage();
      await page.goto(
        '$origin$path',
        waitUntil: WaitUntilState.domcontentloaded,
      );
      final semantics = page.locator('flt-semantics-placeholder');
      await semantics.waitFor(state: WaitForSelectorState.attached);
      await semantics.dispatchEvent('click');
      await page.locator('[aria-label*="Factory API"]').first.waitFor();
      if (calls.length != 1 || calls.first != '/api/status')
        throw StateError('Unexpected public request');
      unavailable = true;
      await page.getByRole('button', name: 'Refresh status').click();
      await page.getByText('Status not achievable').waitFor();
      await page.getByText('Last known state').waitFor();
      if (calls.length != 2 || calls.last != '/api/status')
        throw StateError('Unexpected status retry');
    } catch (_) {
      stderr.writeln('Public route $path, API paths ${calls.join(", ")}');
      rethrow;
    } finally {
      await context.close();
    }
  }
}
