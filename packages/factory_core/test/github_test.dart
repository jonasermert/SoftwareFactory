import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  const key = 'softwarefactory';
  const repo = 'jonasermert/softwarefactory';
  final hash = 'a' * 40;
  late Map<String, dynamic> project;
  late GitHubView view;
  late int time, calls;
  late Object? failure;
  setUp(() {
    failure = null;
    time = calls = 0;
    project = {
      'nameWithOwner': repo,
      'databaseId': 1234,
      'issues': {'nodes': []},
      'pullRequests': {
        'nodes': [
          {
            'number': 31,
            'title': 'Board',
            'state': 'MERGED',
            'updatedAt': '2026-12-18',
            'isDraft': false,
            'reviewDecision': null,
            'headRefOid': hash,
          },
        ],
      },
      'defaultBranchRef': {
        'name': 'main',
        'target': {
          'history': {
            'nodes': [
              {
                'oid': 'b' * 40,
                'messageHeadline': 'Board',
                'committedDate': '2026-12-18',
              },
            ],
          },
        },
      },
    };
    view = GitHubView(
      {
        key: {'repository': repo},
      },
      [key, 'unknown'],
      {key: 1234},
      seconds: () => time,
      reader: (target) async {
        calls++;
        expect(target, repo);
        if (failure is Exception) throw failure!;
        return {
          'data': {'repository': project},
          if (failure != null) 'errors': [failure],
        };
      },
    );
  });
  test(
    'read-only summary, undetermined review, exact commit and single flight',
    () async {
      expect(summaryQuery.trim(), startsWith('query '));
      expect(summaryQuery.toLowerCase(), isNot(contains('mutation')));
      final views = await Future.wait(List.generate(8, (_) => view.get(key)));
      expect(calls, 1);
      expect(views.first['pulls'].single['review'], 'UNKNOWN');
      expect(views.first['pulls'].single['sha'], hash);
      expect(views.first['commits'].single['sha'], 'b' * 40);
      views.first['pulls'].clear();
      expect((await view.get(key))['pulls'], hasLength(1));
    },
  );
  test('disabled projects never hit the provider', () async {
    for (final input in ['unknown', 'demobutton', '../', null, []]) {
      expect(await view.get(input), {'status': 'disabled'});
    }
    expect(calls, 0);
  });
  test('empty repositories and verified renames', () async {
    project['defaultBranchRef'] = null;
    project['nameWithOwner'] = 'jonasermert/FactoryNew';
    expect((await view.get(key))['commits'], isEmpty);
    project['databaseId'] = 12;
    time = 61;
    expect((await view.get(key))['status'], 'stale');
  });
  test(
    'partial responses, invalid names, hashes, numbers and oversized pages fail closed',
    () async {
      failure = 'private';
      expect(await view.get(key), {'status': 'unavailable'});
      failure = null;
      for (final name in ['other/repo', 'sample_apps/../']) {
        project['nameWithOwner'] = name;
        time += 60;
        expect(await view.get(key), {'status': 'unavailable'});
      }
      project['nameWithOwner'] = repo;
      final pull = project['pullRequests']['nodes'].single;
      pull['headRefOid'] = '0';
      time += 60;
      expect(await view.get(key), {'status': 'unavailable'});
      pull['headRefOid'] = hash;
      pull['number'] = false;
      time += 60;
      expect(await view.get(key), {'status': 'unavailable'});
      pull['number'] = 1;
      project['issues'] = {'nodes': List.filled(21, pull)};
      time += 60;
      expect(await view.get(key), {'status': 'unavailable'});
    },
  );
  test('timeout becomes stale and can recover after cache expiry', () async {
    final initial = await view.get(key);
    time = 60;
    failure = TimeoutException('private');
    expect(await view.get(key), {...initial, 'status': 'stale'});
    failure = null;
    time = 119;
    expect((await view.get(key))['status'], 'stale');
    time = 120;
    expect((await view.get(key))['status'], 'ok');
    expect(calls, 3);
  });

  test('test_token_file_works_without_gh', () async {
    final folder = Directory.systemTemp.createTempSync(
      'offline credential fixture ',
    );
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/synthetic.txt')
      ..writeAsStringSync('synthetic-provider-token\n');
    final response = await Process.run(
      Platform.resolvedExecutable,
      ['test/support/offline_graphql.dart'],
      environment: {
        'FACTORY_GITHUB_TOKEN_FILE': file.path,
        'PATH': folder.path,
      },
    );
    expect(response.exitCode, 0, reason: response.stderr);
    expect(response.stdout, isNot(contains('synthetic-provider-token')));
    expect(response.stderr, isNot(contains('synthetic-provider-token')));
    expect(jsonDecode(response.stdout)['demobooks']['pulls'], 5);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
