import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;
import 'package:playwright/playwright.dart' show Playwright;
import 'package:factory_server/factory_server.dart' show Dashboard;
import 'package:shelf/shelf_io.dart' as io;

import 'browser_names.dart';

final class BrowserUnavailable implements Exception {
  const BrowserUnavailable(this.reason);
  final String reason;
}

final class BrowserContractFailure extends FormatException {
  BrowserContractFailure(
    Set<String> remaining, [
    Iterable<String> stopped = const [],
  ]) : unverified = List.unmodifiable(remaining),
       places = List.unmodifiable(stopped),
       super('Incomplete or unstable browser contracts');

  /// Only titles from the expected set. Browser output can contain fixture data.
  final List<String> unverified;

  /// Source positions of failed steps. Messages stay out because they can
  /// contain typed values.
  final List<String> places;
}

final _sourcePlace = RegExp(
  r'^((?:test/|package:factory_browser/)[\w/]+\.dart \d+:\d+)\s',
  multiLine: true,
);

/// Identify launcher failures without copying browser output into evidence.
String? missingBrowserReason(String log) {
  final text = log.toLowerCase().replaceAll('’', "'");
  if (text.contains("executable doesn't exist") ||
      text.contains("executable not found") ||
      text.contains("executable does not exist"))
    return 'Browser missing';
  if (text.contains('host system is missing dependencies') ||
      text.contains('error while loading shared libraries'))
    return 'Absence of browser dependencies';
  return null;
}

/// Compare actual test events with the reference titles. Setup, teardown and
/// loader events may fail a run, but never count towards coverage.
int checkContractEvents(Map<String, dynamic> groups, Iterable<String> lines) {
  Never invalid() =>
      throw const FormatException('Incomplete or unstable browser contracts');
  final remaining = <String>{};
  for (final group in groups.entries) {
    for (final title in group.value as List) {
      if (title is! String ||
          title.isEmpty ||
          !remaining.add('Reference dashboard ${group.key} $title'))
        invalid();
    }
  }
  return checkNamedEvents(remaining, lines);
}

int checkNamedEvents(Set<String> names, Iterable<String> lines) {
  final remaining = {...names};
  final started = <int, String>{};
  final ids = <int>{};
  final completed = <String>{};
  final places = <String>{};
  var done = false;
  var stable = true;
  for (final line in lines) {
    if (done) throw BrowserContractFailure(remaining);
    final Object? event;
    try {
      event = jsonDecode(line);
    } on FormatException {
      throw BrowserContractFailure(remaining);
    }
    if (event is! Map) throw BrowserContractFailure(remaining);
    switch (event['type']) {
      case 'testStart':
        if (event['test'] case {
          'id': final int id,
          'name': final String name,
        }) {
          if (!ids.add(id)) throw BrowserContractFailure(remaining);
          started[id] = name;
        } else {
          throw BrowserContractFailure(remaining);
        }
      case 'testDone':
        final name = started.remove(event['testID']);
        if (name == null) throw BrowserContractFailure(remaining);
        final passed =
            event['result'] == 'success' && event['skipped'] == false;
        if (!passed) stable = false;
        if (event['hidden'] != true) {
          if (!names.contains(name)) {
            stable = false;
          } else if (!completed.add(name)) {
            remaining.add(name);
            stable = false;
          } else if (passed) {
            remaining.remove(name);
          }
        }
      case 'error':
        stable = false;
        if (event['stackTrace'] case final String trace) {
          places.addAll(
            _sourcePlace.allMatches(trace).take(3).map((m) => m.group(1)!),
          );
        }
      case 'done':
        if (event['success'] != true) stable = false;
        done = true;
    }
  }
  if (!stable ||
      !done ||
      names.isEmpty ||
      remaining.isNotEmpty ||
      started.isNotEmpty) {
    throw BrowserContractFailure(remaining, places);
  }
  return names.length;
}

/// A diagnostic filter is available for interactive runs only. The acceptance
/// commands never accept a filter or consume evidence from a filtered run.
Map<String, dynamic> selectBrowserCases(
  Map<String, dynamic> groups,
  String pattern,
) {
  if (pattern.isEmpty) throw const FormatException('Empty title pattern');
  final matcher = RegExp(pattern);
  final selected = <String, dynamic>{};
  for (final entry in groups.entries) {
    final matches = (entry.value as List)
        .where(
          (title) =>
              matcher.hasMatch('Reference dashboard ${entry.key} $title'),
        )
        .toList();
    if (matches.isNotEmpty) selected[entry.key] = matches;
  }
  if (selected.isEmpty) throw const FormatException('No matching browser case');
  return selected;
}

Future<int> runDartContracts(
  Directory root,
  String browser, {
  bool reference = false,
  String? grep,
}) async {
  if (!browsers.contains(browser))
    throw const FormatException('Unknown browser');
  final expected = jsonDecode(
    await File(p.join(root.path, 'docs', 'contracts', 'browsers.json'))
        .readAsString(),
  );
  final cases = grep == null ? expected : selectBrowserCases(expected, grep);
  final out = await Directory.systemTemp.createTemp('browser-events-');
  try {
    final report = File(p.join(out.absolute.path, 'events.json'));
    final diagnostics = StringBuffer();
    final processes = LocalProcesses(
      (line, {required isError}) {
        if (diagnostics.length < 65536) diagnostics.write(line);
        (isError ? stderr : stdout).write(line);
      },
      environment: {
        'FACTORY_BROWSER': browser,
        'DART_TEST_BOARD': reference ? 'reference' : 'shelf',
      },
    );
    final code = await processes.run(
      Command('.', [
        Platform.resolvedExecutable,
        'test',
        '--reporter',
        'expanded',
        '--file-reporter',
        'json:${report.path}',
        if (grep != null) '--name=$grep',
        'test/reference_contracts_test.dart',
      ]),
      Directory(p.join(root.absolute.path, 'packages', 'factory_browser')),
      const Duration(minutes: 12),
      Cancellation(),
    );
    if (code != 0 ||
        !report.existsSync() ||
        report.lengthSync() > 16 * 1024 * 1024) {
      final missing = missingBrowserReason(diagnostics.toString());
      if (missing != null) throw BrowserUnavailable(missing);
      throw StateError('Browser contract checks failed for $browser');
    }
    return checkContractEvents(cases, await report.readAsLines());
  } finally {
    await out.delete(recursive: true);
  }
}

Future<int> runFlutterContracts(Directory root, String browser) async {
  if (!browsers.contains(browser))
    throw const FormatException('Unknown browser');
  final expected = {
    'live dashboard transport, conditional snapshots and concurrent writes',
    '$browser · public status at 320px',
    '$browser · GitHub preview, local import and scoped viewer',
    '$browser · cancel a live terminal job and switch projects',
    '$browser · scoped run history and report downloads',
    '$browser · touch board, task dependencies and conflicting edits',
    '$browser · private sprint and viewer filters across sign-in and reload',
    '$browser · compiled Flutter sprint, order, evidence replacement and release approval',
    '$browser · direct task link, authenticated reload and logout with isolated profiles',
  };
  final env = <String, String>{
    ...checkoutEnvironment(Platform.environment),
    'FACTORY_WEB_ACCEPTANCE': '1',
    'FACTORY_WEB_ENGINE': browser,
  };
  final driver = await Playwright.create();
  for (final engine in [driver.chromium, driver.firefox, driver.webkit]) {
    if (engine.name != browser) continue;
    final key = 'FACTORY_PROBE_${engine.name.toUpperCase()}';
    final path = Platform.environment[key];
    env[key] = path == null || path == 'bundled'
        ? engine.executablePath()
        : path;
  }
  final temp = await Directory.systemTemp.createTemp('flutter-contracts-');
  try {
    final report = File(p.join(temp.absolute.path, 'events.json'));
    final processes = LocalProcesses(
      (text, {required isError}) {},
      environment: env,
      inherit: false,
    );
    final code = await processes.run(
      Command('.', [
        Platform.resolvedExecutable,
        'test',
        '-j',
        '1',
        '--file-reporter',
        'json:${report.path}',
        'test/flutter_transport_test.dart',
        'test/flutter_status_test.dart',
        'test/flutter_issues_test.dart',
        'test/flutter_terminal_test.dart',
        'test/flutter_reports_test.dart',
        'test/flutter_board_test.dart',
        'test/flutter_planning_test.dart',
        'test/task_entry_test.dart',
      ]),
      Directory(p.join(root.path, 'packages', 'factory_browser')),
      // The private view and task board journeys each have a separate profile.
      planningBudget(browser) + const Duration(minutes: 14),
      Cancellation(),
    );
    if (!report.existsSync() || report.lengthSync() > 16 * 1024 * 1024) {
      throw BrowserContractFailure(expected);
    }
    final count = checkNamedEvents(expected, await report.readAsLines());
    if (code != 0) throw BrowserContractFailure({});
    return count;
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<T> withFlutterBoard<T>(
  Directory root,
  Future<T> Function(int) exercise,
) async {
  if ((Platform.environment['FACTORY_GITHUB'] ?? '').isNotEmpty ||
      (Platform.environment['FACTORY_WEB_CHECKOUTS'] ?? '').isNotEmpty) {
    throw StateError('Isolated web configuration required');
  }
  final state = await Directory.systemTemp.createTemp('flutter-http-');
  try {
    final web = Directory(
      p.join(root.path, 'apps', 'factory_dashboard', 'build', 'dart-web'),
    );
    final app = await Dashboard.open(root, state, web: web, dartFactory: true);
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      try {
        io.serveRequests(server, app.handler(server.port));
        return await exercise(server.port);
      } finally {
        await server.close(force: true);
      }
    } finally {
      await app.close();
    }
  } finally {
    await state.delete(recursive: true);
  }
}
