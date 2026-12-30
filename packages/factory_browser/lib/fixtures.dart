import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;

const _project = 'softwarefactory';
const _repository = 'jonasermert/softwarefactory';

/// Simulated issue previews do not configure a live GitHub target. Keep the
/// setup diagnostics and publication boundary intact.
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
