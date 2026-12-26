import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:playwright/playwright.dart';
import 'package:playwright_test/playwright_test.dart' show expectLocator;
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_static/shelf_static.dart';

import 'package:factory_browser/editor.dart';
import 'package:factory_browser/fresh_profile.dart' show createScopedViewer;
import 'package:test/test.dart';

import 'flutter_browsers.dart';

/// Use a disposable profile and a credential valid only for this process.
/// Never accept an outside URL, port, account or password.
Future<Map<String, dynamic>> freshProfile(
  Directory root,
  Directory build, {
  required String engine,
  String? executable,
  Directory? previous,
  bool exerciseEdits = false,
}) async {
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
        // Keep the API, cookie and board unchanged across a static rollout.
        var oldAssets = previous != null;
        final current = app.handler(server.port);
        final prior = previous == null
            ? null
            : createStaticHandler(
                previous.path,
                defaultDocument: 'index.html',
                serveFilesOutsidePath: false,
              );
        io.serveRequests(server, (request) async {
          if (oldAssets &&
              prior != null &&
              !request.url.path.startsWith('api/')) {
            final response = await prior(request);
            return response.change(
              headers: {...response.headers, 'cache-control': 'no-store'},
            );
          }
          return current(request);
        });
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
          final budget = previous == null
              ? int.tryParse(
                  Platform.environment['FACTORY_INTERACTION_BUDGET_MS'] ?? '',
                )
              : null;
          if (budget != null && (budget < 1000 || budget > 8000))
            throw ArgumentError('Expected 1000–8000 ms');
          final scenarios = previous != null
              ? [(980, 'upgrade')]
              : [
                  if (budget != null) ...[(390, 'baseline'), (390, 'delayed')],
                  (390, 'current'),
                  (1360, 'current'),
                ];
          for (final (width, trial) in scenarios) {
            final upgrade = width == 980;
            final responses = <Future<String>>[];
            String scriptHash(Directory dir) => sha256
                .convert(
                  File(p.join(dir.path, 'main.dart.js')).readAsBytesSync(),
                )
                .toString();
            final context = await browser.newContext(
              viewport: (width: width, height: 850),
              serviceWorkers: 'block',
            );
            final requests = <String>[];
            try {
              if ((await context.cookies()).isNotEmpty)
                throw StateError('Expected empty browser profile');
              var interrupt = width == 390;
              await context.routeWebSocket('**/*', (route) => route.close());
              await context.route('**/*', (route) async {
                final url = Uri.tryParse(route.request().url());
                if (url != null &&
                    url.scheme == 'http' &&
                    url.authority == '127.0.0.1:${server.port}') {
                  if (trial == 'delayed' && url.path == '/api/snapshot') {
                    await Future<void>.delayed(Duration(milliseconds: budget!));
                  }
                  if (interrupt && url.path == '/api/login') {
                    interrupt = false;
                    await route.abort();
                    return;
                  }
                  await route.continue_();
                } else {
                  await route.abort();
                }
              });
              final page = await context.newPage().timeout(
                const Duration(seconds: 30),
              );
              page.setDefaultTimeout(const Duration(seconds: 20));
              final saved = Completer<void>();
              page.onResponse.listen((reply) {
                final path = Uri.tryParse(reply.url())?.path;
                if (path == '/api/tasks' && !saved.isCompleted)
                  saved.complete();
                if (path == '/main.dart.js') {
                  responses.add(
                    reply.body().then((bytes) {
                      expect(reply.headers()['cache-control'], 'no-store');
                      return sha256.convert(bytes).toString();
                    }),
                  );
                }
                if (const [
                  '/api/login',
                  '/api/snapshot',
                  '/api/overview',
                  '/api/tasks',
                ].contains(path)) {
                  requests.add('$path ${reply.status()}');
                }
              });
              final link = '$origin/tasks/1';
              Future<void> open({bool reload = false}) async {
                if (reload) {
                  await page.reload();
                } else {
                  await page.goto(oldAssets ? origin : link);
                }
                final semantics = page.locator('flt-semantics-placeholder');
                await semantics.waitFor(state: WaitForSelectorState.attached);
                await semantics.dispatchEvent('click');
              }

              final title = page.getByRole('textbox', name: 'Title');
              final signIn = page.getByRole('textbox', name: 'Username');
              final watch = Stopwatch()..start();
              await open();
              await signIn.waitFor();
              expect(await title.count(), 0);
              await signIn.click();
              await page
                  .locator(
                    'input[aria-label="Username"]:focus,textarea[aria-label="Username"]:focus',
                  )
                  .waitFor(state: WaitForSelectorState.attached);
              watch.stop();
              print(
                'First focus $trial at $width px: ${watch.elapsedMilliseconds} ms',
              );
              if (width == 390 && budget != null) {
                expect(watch.elapsedMilliseconds > budget, trial == 'delayed');
                if (trial != 'current') {
                  expect(await Future.wait(responses), [scriptHash(build)]);
                  continue;
                }
              }
              Future<void> focus(String key, String field) async {
                await page.keyboard.press(key);
                await page
                    .locator(
                      'input[aria-label="$field"]:focus,textarea[aria-label="$field"]:focus',
                    )
                    .waitFor(state: WaitForSelectorState.attached);
                print('$engine $key → $field');
              }

              await focus('Tab', 'Password');
              await focus('Shift+Tab', 'Username');
              Future<void> authenticate(String name, String secret) async {
                for (final (label, value) in [
                  ('Username', name),
                  ('Password', secret),
                ]) {
                  if (label == 'Password') await focus('Tab', label);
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
              }

              await authenticate('admin', password);
              if (width == 390) {
                await page
                    .getByRole(
                      'alert',
                      name: 'Servers not available.',
                      exact: true,
                    )
                    .waitFor();
                expect(interrupt, isFalse);
                expect(
                  requests.where((r) => r.startsWith('/api/login')),
                  isEmpty,
                );
                // No refilling or automatic re-submit after a failed POST.
                await page.getByRole('button', name: 'Open dashboard').click();
              }
              if (upgrade) {
                await page.getByRole('button', name: 'Open board').waitFor();
                final oldHash = scriptHash(previous!);
                expect(oldHash, isNot(scriptHash(build)));
                expect(await Future.wait(responses), [oldHash]);
                responses.clear();
                oldAssets = false;
                await open();
              }
              await title.waitFor();
              expect(await Future.wait(responses), [scriptHash(build)]);
              responses.clear();
              expect(
                requests.where((r) => r == '/api/login 200'),
                hasLength(1),
              );
              expect(page.url(), link);
              await open(reload: true);
              await title.waitFor();
              expect(await Future.wait(responses), [scriptHash(build)]);
              expect(page.url(), link);
              if (exerciseEdits || upgrade) {
                const actor = {'name': 'admin', 'role': 'admin'};
                Future<RowData> card() async =>
                    ((await app.board.read(actor))['tasks'] as List)
                        .singleWhere((r) => r['id'] == 1);
                final before = await card();
                final stale = width == 1360;
                const winner = 'Newer saved revision';
                final edited = upgrade
                    ? 'Saved before rollback'
                    : 'Mobile release edit';
                await title.click();
                final editor = page.locator(
                  'input[aria-label="Title"]:focus,textarea[aria-label="Title"]:focus',
                );
                await editor.waitFor(state: WaitForSelectorState.attached);
                await expectLocator(editor)
                    .toHaveValue(before['title'] as String);
                await fillEditor(
                  stale ? 'Old browser revision' : edited,
                  editor.fill,
                  editor.inputValue,
                );
                if (stale) {
                  await app.db.write(
                    () => app.board.change({
                      'id': 1,
                      'revision': before['revision'],
                      'patch': {'title': winner},
                    }, actor),
                  );
                }
                await page
                    .getByRole('button', name: 'Save', exact: true)
                    .click();
                if (stale) {
                  await page
                      .locator('[aria-modal="true"]')
                      .waitFor(state: WaitForSelectorState.detached);
                  await page
                      .getByRole(
                        'alert',
                        name: 'This card has since been changed. The current status has been loaded.',
                        exact: true,
                      )
                      .waitFor();
                }
                await saved.future.timeout(const Duration(seconds: 15));
                expect(requests.where((r) => r.startsWith('/api/tasks ')), [
                  stale ? '/api/tasks 409' : '/api/tasks 200',
                ]);
                final after = await card();
                expect(after['revision'], before['revision'] + 1);
                expect(after['title'], stale ? winner : edited);
                if (upgrade) {
                  // Swap only the static client. The previous build must
                  // read the new revision through its own board UI.
                  responses.clear();
                  oldAssets = true;
                  await open();
                  await page.getByRole('button', name: 'Open board').click();
                  await page
                      .getByRole('button', name: edited, exact: true)
                      .waitFor();
                  expect(await Future.wait(responses), [scriptHash(previous!)]);
                  responses.clear();
                  oldAssets = false;
                }
                // The card may be outside the virtualized viewport. Reopen
                // the deep link and verify the actual editor value.
                await open();
                await title.waitFor();
                await title.click();
                await editor.waitFor(state: WaitForSelectorState.attached);
                await expectLocator(editor)
                    .toHaveValue(stale ? winner : edited);
                if (upgrade) {
                  expect(await Future.wait(responses), [scriptHash(build)]);
                  expect(page.url(), link);
                  expect((await card())['revision'], after['revision']);
                  expect(requests.where((r) => r.startsWith('/api/login ')), [
                    '/api/login 200',
                  ]);
                  expect(requests.where((r) => r.startsWith('/api/tasks ')), [
                    '/api/tasks 200',
                  ]);
                  print('$engine · verified client rollback and re-upgrade');
                }
              }
              await page
                  .getByRole('button', name: 'Cancel', exact: true)
                  .click();
              final secret = base64Url.encode(
                List.generate(32, (_) => random.nextInt(256)),
              );
              await page.getByRole('button', name: 'My account').click();
              if (exerciseEdits && width == 1360) {
                await createScopedViewer(page, origin, 'viewer', secret);
                final rows = await app.db.rows(
                  'SELECT name,display,role,projects FROM accounts ORDER BY name',
                );
                expect(rows.first['display'], 'Admin Web');
                expect(rows.last['name'], 'viewer');
                expect(rows.last['role'], 'viewer');
                expect(jsonDecode(rows.last['projects']), ['softwarefactory']);
              }
              await page
                  .getByRole('button', name: 'Sign out', exact: true)
                  .first
                  .click();
              await signIn.waitFor();
              expect(page.url(), '$origin/');
              await open();
              await signIn.waitFor();
              expect(await title.count(), 0);
              expect(requests, contains('/api/snapshot 401'));
              expect(requests, contains('/api/snapshot 200'));
              if (exerciseEdits && width == 1360) {
                await signIn.click();
                await authenticate('viewer', secret);
                await page.getByText('Comments and progress').waitFor();
                await page.getByText('Newer saved revision').first.waitFor();
                expect(await title.count(), 0);
                expect(
                  await page.getByRole('textbox', name: 'Comments').count(),
                  0,
                );
                expect(
                  await page
                      .getByRole('button', name: 'Save', exact: true)
                      .count(),
                  0,
                );
                await page
                    .getByRole('button', name: 'Close', exact: true)
                    .first
                    .click();
                await page.getByRole('button', name: 'My account').waitFor();
                expect(
                  await page.getByRole('button', name: 'New task').count(),
                  0,
                );
                await page
                    .getByRole('button', name: 'Projects', exact: true)
                    .click();
                await page
                    .getByLabel('Repositories', exact: true)
                    .first
                    .waitFor();
                for (final label in [
                  'Backups',
                  'Security',
                  'Monitoring',
                  'Releases',
                  'Acceptance',
                ]) {
                  expect(
                    await page.getByLabel(label, exact: true).count(),
                    0,
                    reason: label,
                  );
                }
                await page.getByRole('button', name: 'My account').click();
                await page
                    .getByLabel(RegExp('Projects · softwarefactory'))
                    .first
                    .waitFor();
                expect(
                  await page.getByRole('button', name: 'Create Users').count(),
                  0,
                );
                for (final label in ['User', 'Audit-Log']) {
                  expect(
                    await page.getByLabel(label, exact: true).count(),
                    0,
                    reason: label,
                  );
                }

                expect(
                  requests.where((r) => r == '/api/login 200'),
                  hasLength(2),
                );
                expect(requests.where((r) => r.startsWith('/api/tasks ')), [
                  '/api/tasks 409',
                ]);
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
            'freshContexts': scenarios.length,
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

void main() {
  final engine = Platform.environment['FACTORY_TASK_ENGINE'] ?? 'chromium';
  final full = Platform.environment['FACTORY_WEB_ACCEPTANCE'] == '1';
  final previous = Platform.environment['FACTORY_PREVIOUS_WEB'];
  final selected = full
      ? requiredBrowsers(Platform.environment)
      : {engine: Platform.environment['FACTORY_TASK_${engine.toUpperCase()}']};
  for (final entry in selected.entries) {
    final engine = entry.key;
    final bin = entry.value;
    Future<Map<String, dynamic>> run({Directory? previous}) {
      final root = Directory('../..').absolute;
      return freshProfile(
        root,
        Directory(
          p.join(root.path, 'apps', 'factory_dashboard', 'build', 'dart-web'),
        ),
        engine: engine,
        executable: bin,
        exerciseEdits: full,
        previous: previous,
      );
    }

    test(
      '${full ? "$engine · " : ""}direct task link, authenticated reload and logout with isolated profiles',
      () async {
        final result = await run();
        print('$engine ${result["version"]}');
        expect(
          result['freshContexts'],
          2 +
              (Platform.environment.containsKey('FACTORY_INTERACTION_BUDGET_MS')
                  ? 2
                  : 0),
        );
      },
      skip: bin == null,
      timeout: const Timeout(Duration(minutes: 3)),
    );
    if (previous != null) {
      test(
        '$engine · static client rollback and re-upgrade',
        () async {
          final result = await run(previous: Directory(previous));
          expect(result['freshContexts'], 1);
        },
        skip: bin == null,
        timeout: const Timeout(Duration(minutes: 3)),
      );
    }
  }
}
