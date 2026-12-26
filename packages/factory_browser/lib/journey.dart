import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart' show WebVersions;
import 'package:playwright/playwright.dart';

const _names = ['chromium', 'firefox', 'webkit'];
typedef JourneyReport = Map<String, dynamic>;

String journeyUrl(int port, String path) {
  if (port < 1 ||
      port > 65535 ||
      path.startsWith('/') ||
      !RegExp(r'^[a-zA-Z0-9_/-]*$').hasMatch(path)) {
    throw const FormatException('Relative route required');
  }
  return 'http://127.0.0.1:$port/probe/$path';
}

JourneyReport compareJourneys(JourneyReport results) {
  final missing = [
    for (final name in _names)
      if (!results.containsKey(name)) name,
  ];
  final focus = [for (final row in results.values) row['focus']];
  final matched =
      missing.isEmpty &&
      focus.every(
        (order) =>
            order is List &&
            order.isNotEmpty &&
            order.every((key) => key is String && key.isNotEmpty),
      ) &&
      focus.map(jsonEncode).toSet().length == 1;
  return {'missing': missing, 'matched': matched};
}

void validateJourney(JourneyReport plan) {
  if (plan['route'] is! String ||
      plan['manifest'] is! Map ||
      !(plan['manifest'] as Map).entries.every(
        (entry) =>
            entry.key is String &&
            entry.value is String &&
            RegExp(r'^[a-f0-9]{64}$').hasMatch(entry.value),
      ) ||
      plan['keys'] is! List ||
      !(plan['keys'] as List).every(
        const ['Tab', 'Shift+Tab', 'Escape', 'Enter'].contains,
      ) ||
      ![
        'ready',
        'updated',
        if (plan.containsKey('submit')) ...['submit', 'offlineNotice'],
      ].every(
        (key) => plan[key] is String && (plan[key] as String).trim().isNotEmpty,
      )) {
    throw const FormatException('Invalid browser journey');
  }
  journeyUrl(1, plan['route']);
}

Future<void> _restrict(BrowserContext context, Uri target) async {
  await context.routeWebSocket('**/*', (route) => route.close());
  await context.route('**/*', (route) async {
    final uri = Uri.tryParse(route.request().url());
    if (uri != null &&
        uri.scheme == target.scheme &&
        uri.authority == target.authority) {
      await route.continue_();
    } else {
      await route.abort();
    }
  });
}

Future<JourneyReport> exerciseJourney(
  Browser browser,
  WebVersions versions,
  Directory after,
  int port,
  JourneyReport plan,
) async {
  validateJourney(plan);
  final url = journeyUrl(port, plan['route']);
  final context = await browser.newContext(
    serviceWorkers: 'block',
    acceptDownloads: false,
  );
  try {
    await _restrict(context, Uri.parse(url));
    final page = await context.newPage();
    await page.goto(url);
    await page.locator(plan['ready']).first.waitFor();
    final first = await page.evaluate('performance.now()');
    await page.evaluate("localStorage.setItem('factoryProbe','ok')");
    const probe = "localStorage.getItem('factoryProbe')";
    final isolated = await browser.newContext(
      serviceWorkers: 'block',
      acceptDownloads: false,
    );
    try {
      await _restrict(isolated, Uri.parse(url));
      final other = await isolated.newPage();
      await other.goto(url);
      if (await other.evaluate(probe) != null)
        throw StateError('Shared storage');
    } finally {
      await isolated.close();
    }
    await page.reload();
    await page.locator(plan['ready']).first.waitFor();
    if (page.url() != url) throw StateError('Route changed');
    final order = <String?>[];
    for (final key in plan['keys']) {
      await page.keyboard.press(key);
      order.add(
        await page.evaluate(
          "document.activeElement?.getAttribute('data-testid')",
        ),
      );
    }
    if (plan.containsKey('submit')) {
      await context.setOffline(true);
      try {
        await page.locator(plan['submit']).click();
        await page.locator(plan['offlineNotice']).waitFor();
      } finally {
        await context.setOffline(false);
      }
    }
    versions.activate(after, (plan['manifest'] as Map).cast<String, String>());
    await page.reload();
    await page.locator(plan['updated']).first.waitFor();
    if (await page.evaluate(probe) != 'ok') throw StateError('Profile lost');
    return {'firstVisitMs': first, 'focus': order};
  } finally {
    await context.close();
  }
}

Future<JourneyReport> runJourneys(
  Directory before,
  Directory after,
  JourneyReport plan,
) async {
  validateJourney(plan);
  final runtime = await Playwright.create();
  final results = <String, dynamic>{};
  for (final entry in {
    'chromium': runtime.chromium,
    'firefox': runtime.firefox,
    'webkit': runtime.webkit,
  }.entries) {
    final setting =
        Platform.environment['FACTORY_PROBE_${entry.key.toUpperCase()}'];
    final engine = entry.value;
    String? executable;
    if (setting != null && setting != 'bundled') {
      executable = setting;
    } else {
      try {
        executable = engine.executablePath();
      } on PlaywrightException {
        continue;
      }
    }
    if (!File(executable).existsSync()) continue;
    final versions = WebVersions(before);
    final server = await versions.serve(base: '/probe/');
    try {
      final browser = await engine.launch(executablePath: executable);
      try {
        results[entry.key] = await exerciseJourney(
          browser,
          versions,
          after,
          server.port,
          plan,
        );
      } finally {
        await browser.close();
      }
    } finally {
      await server.close(force: true);
    }
  }
  return {'engines': results, 'comparison': compareJourneys(results)};
}
