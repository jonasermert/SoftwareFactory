import 'dart:io';

import 'package:factory_browser/browser_names.dart';
import 'package:path/path.dart' as p;
import 'package:playwright/playwright.dart' show Browser, BrowserContext;

/// The full run must never silently pass by skipping a missing engine.
Map<String, String> requiredBrowsers(Map<String, String> env) {
  final paths = <String, String>{};
  final selected = env['FACTORY_WEB_ENGINE'];
  if (selected != null && !browsers.contains(selected)) {
    throw StateError('Unknown browser selection');
  }
  final required = selected == null ? browsers : [selected];
  for (final engine in required) {
    final key = 'FACTORY_PROBE_${engine.toUpperCase()}';
    final value = env[key];
    if (value == null || !p.isAbsolute(value) || !File(value).existsSync()) {
      throw StateError('Expected an installed browser at $key');
    }
    paths[engine] = File(value).resolveSymbolicLinksSync();
  }
  if (paths.values.toSet().length != required.length) {
    throw StateError('Use distinct browser installations');
  }
  return paths;
}

Future<BrowserContext> localContext(Browser browser, String origin) async {
  final context = await browser.newContext(
    baseURL: origin,
    serviceWorkers: 'block',
  );
  await context.routeWebSocket('**/*', (route) => route.close());
  await context.route('**/*', (route) async {
    final uri = Uri.parse(route.request().url());
    if (uri.scheme == 'http' && uri.origin == origin) {
      await route.continue_();
    } else {
      await route.abort();
    }
  });
  return context;
}
