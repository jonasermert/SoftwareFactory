@Timeout(Duration(seconds: 90))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_browser/compatibility.dart';
import 'package:playwright_test/playwright_test.dart';

import 'package:factory_browser/reference_board.dart';

part 'reference/status.dart';
part 'reference/terminal.dart';
part 'reference/dashboard.dart';
part 'reference/acceptance.dart';
part 'reference/planning.dart';
part 'reference/orders.dart';

late Page page;
late String _origin;

void main() {
  final engine = Platform.environment['FACTORY_BROWSER'];
  group(
    'Reference dashboard',
    () => _registerContracts(engine ?? 'chromium'),
    skip: engine == null
        ? 'Set FACTORY_BROWSER after building apps/web'
        : false,
  );
}

void _registerContracts(String engine) {
  if (!browsers.contains(engine)) throw FormatException('Unknown browser');
  final ready = Completer<int>();
  final done = Completer<void>();
  late Future<void> lifecycle;
  Browser? browser;
  setUpAll(() async {
    final serve = Platform.environment['DART_TEST_BOARD'] == 'reference'
        ? withReferenceBoard<void>
        : withCompatibilityBoard<void>;
    lifecycle =
        serve(Directory('../..').absolute, (port) async {
          ready.complete(port);
          await done.future;
        }).catchError((Object error, StackTrace stack) {
          if (ready.isCompleted) Error.throwWithStackTrace(error, stack);
          ready.completeError(error, stack);
        });
    _origin = 'http://127.0.0.1:${await ready.future}';
    final driver = await Playwright.create();
    final selected = switch (engine) {
      'webkit' => driver.webkit,
      'firefox' => driver.firefox,
      _ => driver.chromium,
    };
    browser = await selected.launch(
      executablePath: Platform.environment[engine.toUpperCase()],
    );
  });
  tearDownAll(() async {
    try {
      await browser?.close();
    } finally {
      done.complete();
      await lifecycle;
    }
  });
  setUp(() async {
    final context = await browser!.newContext(
      baseURL: _origin,
      serviceWorkers: 'block',
    );
    addTearDown(context.close);
    await context.routeWebSocket('**/*', (route) => route.close());
    await context.route('**/*', (route) async {
      final url = Uri.parse(route.request().url());
      if (url.scheme == 'http' && url.origin == _origin) {
        await route.continue_();
      } else {
        await route.abort();
      }
    });
    page = await context.newPage();
    page.setDefaultTimeout(const Duration(seconds: 12));
  });
  group('Public status', _status);
  group('Terminal', _terminal);
  group('Dashboard', _dashboard);
  group('Acceptance', _acceptance);
  group('Planning', _planning);
  group('Orders', _orders);
}

Locator button(Page p, String name) =>
    p.getByRole('button', name: name, exact: true);
Future<void> login(Page p, [String name = 'admin']) async {
  await p.goto('/');
  await p.getByLabel('Username').fill(name);
  await p.getByLabel('Password').fill('test-only-password');
  // A slow password verifier can take longer than a locator assertion.
  // Wait for the two real HTTP responses within the client's 12 s deadline.
  Future<void> check(String path) async {
    final result = await p.waitForResponse(
      predicate: (r) => r.url() == '$_origin/api/$path',
    );
    expect(result.status(), 200, reason: path);
  }

  await Future.wait([
    check('login'),
    check('snapshot'),
    button(p, 'Open dashboard').click(),
  ]);
  await expectLocator(p.getByRole('heading', name: 'Overview')).toBeVisible();
}

Future<void> _fits(int width) async {
  final html = await page.locator('html').elementHandle();
  final size = await html.getProperty('scrollWidth');
  try {
    expect(await size.jsonValue(), lessThanOrEqualTo(width));
  } finally {
    await size.dispose();
    await html.dispose();
  }
}

Future<APIResponse> _post(String endpoint, Map<String, dynamic> body) =>
    page.request.post(
      '$_origin/api/$endpoint',
      data: body,
      headers: {'origin': _origin, 'content-type': 'application/json'},
    );

void _includes(dynamic actual, Map<String, dynamic> expected) {
  expect(actual, isA<Map>());
  for (final entry in expected.entries) {
    expect(actual, containsPair(entry.key, entry.value));
  }
}

FilePayload _upload(Object contents, {String name = 'check.json'}) => (
  name: name,
  mimeType: 'application/json',
  buffer: utf8.encode(jsonEncode(contents)),
);
Future<Map<String, dynamic>> _download(Download file) async =>
    jsonDecode(await File((await file.path())!).readAsString());

// WebKit reports the filename after it announces the download.
Future<void> _completed(Download file, String expected) async {
  final path = await file.path();
  expect(await file.failure(), isNull);
  expect(path, isNotNull);
  expect(await File(path!).length(), greaterThan(0));
  expect(file.suggestedFilename(), expected);
}

// Preserve the compatibility suite's per-engine failure screenshots. The
// board, users and providers are disposable test data.
void browserCase(String name, Future<void> Function() body) {
  test(name, () async {
    try {
      await body();
    } catch (error, stack) {
      try {
        final engine = Platform.environment['FACTORY_BROWSER']!;
        final folder = Directory('../../apps/web/test-results/$engine');
        await folder.create(recursive: true);
        final id = name.replaceAll(RegExp('[^a-zA-Z0-9]+'), '-');
        final time = DateTime.now().toUtc().microsecondsSinceEpoch;
        final file = File.fromUri(folder.absolute.uri.resolve('$id-$time.png'));
        final screenshot = await page.screenshot(
          timeout: const Duration(seconds: 5),
        );
        await file.create(exclusive: true);
        await file.writeAsBytes(screenshot);
        stderr.writeln('Browser failure screenshot: ${file.path}');
      } catch (_) {
        stderr.writeln('No failure screenshot available');
      }
      Error.throwWithStackTrace(error, stack);
    }
  });
}
