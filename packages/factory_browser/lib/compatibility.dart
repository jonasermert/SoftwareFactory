import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as io;

import 'browser_names.dart';
import 'dart_contracts.dart';

export 'browser_names.dart';

const _project = 'softwarefactory';
const _repository = 'jonasermert/softwarefactory';
const _password = 'test-only-password';

/// Simulated issue previews do not configure a live GitHub target. Keep the
/// original fixture's setup diagnostics and publication boundary intact.
final class OfflinePreview extends GitHubView {
  @override
  bool enabled(String key) => false;

  OfflinePreview()
    : super(
        const {
          _project: {'repository': _repository},
        },
        [_project],
        const {_project: 1000000001},
        resource: (_) async => throw StateError('Offline test provider'),
        reader: (repo) async => {
          'data': {
            'repository': {
              'nameWithOwner': repo,
              'databaseId': 1000000001,
              'defaultBranchRef': null,
              'pullRequests': {'nodes': []},
              'issues': {
                'nodes': [
                  for (final number in [78, 79])
                    {
                      'number': number,
                      'title': 'Test order $number',
                      'state': 'OPEN',
                      'updatedAt': DateTime.now().toUtc().toIso8601String(),
                    },
                ],
              },
            },
          },
        },
      );
}

/// Fresh local Git fixture shared by both compiled dashboard tests.
Future<File> createBrowserCheckout(Directory profile) async {
  final dir = await profile.createTemp('checkout-');
  for (final args in [
    ['init', '-b', 'main'],
    ['remote', 'add', 'origin', 'https://github.com/$_repository.git'],
    [
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.invalid',
      'commit',
      '--allow-empty',
      '-m',
      'fixture',
    ],
  ]) {
    final result = await Process.run(
      'git',
      args,
      workingDirectory: dir.path,
      includeParentEnvironment: false,
      environment: {
        for (final entry in Platform.environment.entries)
          if (!entry.key.toUpperCase().startsWith('GIT_'))
            entry.key: entry.value,
        'GIT_CONFIG_NOSYSTEM': '1',
        'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
      },
    );
    if (result.exitCode != 0)
      throw StateError('Cannot prepare test repository');
  }
  final config = await File(p.join(profile.path, 'checkouts.json'))
      .create(exclusive: true);
  return config.writeAsString(
    jsonEncode({_project: dir.resolveSymbolicLinksSync()}),
  );
}

/// Migrated fixture for running the existing browser contracts against Shelf.
/// The caller cannot select a database, provider, listening address or port.
Future<T> withCompatibilityBoard<T>(
  Directory root,
  Future<T> Function(int port) exercise,
) async {
  final web = Directory(
    p.join(root.path, 'apps', 'factory_dashboard', 'build', 'web'),
  );
  if (!File(p.join(web.path, 'factory.js')).existsSync())
    throw StateError('Build apps/web first');
  if (Platform.environment.keys.any(
    (key) => key.startsWith('FACTORY_') && key != 'FACTORY_BROWSER',
  )) {
    throw StateError(
      'Run the browser contracts without operator configuration',
    );
  }
  final temp = await Directory.systemTemp.createTemp('browser-contract-');
  try {
    final app = await Dashboard.open(
      root,
      temp,
      web: web,
      webCheckoutConfig: await createBrowserCheckout(temp),
      gitHubView: OfflinePreview(),
    );
    try {
      await app.access.bootstrap('admin', _password);
      final session = await app.access.login({
        'name': 'admin',
        'password': _password,
      });
      for (final (name, role) in [
        ('reviewer', 'operator'),
        ('viewer', 'viewer'),
      ]) {
        await app.access.account(session.token, session.sid.toString(), {
          'action': 'create',
          'name': name,
          'password': _password,
          'role': role,
          'enabled': true,
          'projects': [_project],
        });
      }
      await app.access.account(session.token, session.sid.toString(), {
        'action': 'logout',
      });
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
    await temp.delete(recursive: true);
  }
}

({String status, String reason}) browserResult(Map stats) {
  for (final key in ['unexpected', 'flaky', 'skipped', 'expected']) {
    if (stats[key] is! int || stats[key] < 0)
      throw const FormatException('Invalid Playwright statistics');
  }
  if (stats['unexpected'] != 0 || stats['flaky'] != 0)
    return (status: 'failed', reason: 'Incorrect or unstable tests');
  if (stats['skipped'] != 0 || stats['expected'] == 0) {
    return (
      status: 'skipped',
      reason: "${stats['expected']} passed, ${stats['skipped']} Skipped",
    );
  }
  return (status: 'passed', reason: "${stats['expected']} Tests passed");
}

Future<({String status, String reason})> runContracts(
  Directory root,
  String browser, {
  bool reference = false,
}) async {
  if (!browsers.contains(browser))
    throw const FormatException('Unknown browser');
  if (!File(
    p.join(
      root.path,
      'apps',
      'factory_dashboard',
      'build',
      'web',
      'factory.js',
    ),
  ).existsSync()) {
    return (status: 'missing', reason: 'Web build missing');
  }
  try {
    final count = await runDartContracts(root, browser, reference: reference);
    return browserResult({
      'expected': count,
      'unexpected': 0,
      'skipped': 0,
      'flaky': 0,
    });
  } on BrowserUnavailable catch (error) {
    return (status: 'missing', reason: error.reason);
  } on FormatException {
    return (status: 'failed', reason: 'Incorrect or unstable tests');
  }
}
