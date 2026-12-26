import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'repository.dart';

export 'repository.dart' show validRepository;

const summaryQuery = r'''
query FactorySummary($owner:String!, $name:String!) {
  repository(owner:$owner, name:$name) {
    nameWithOwner databaseId
    pullRequests(first:20,orderBy:{field:UPDATED_AT,direction:DESC}) {
      nodes { number title state isDraft reviewDecision headRefOid updatedAt }
    }
    issues(first:20,orderBy:{field:UPDATED_AT,direction:DESC}) {
      nodes { number title state updatedAt }
    }
    defaultBranchRef {
      name target { ... on Commit {
        history(first:20) { nodes { oid messageHeadline committedDate } }
      } }
    }
  }
}
''';

typedef GitHubReader = Future<Object?> Function(String repository);
typedef _Json = Map<String, dynamic>;

bool validGitHubId(Object? value) =>
    value is int && value > 0 && value < (1 << 53);

Future<Object?> _boundedJson(Stream<List<int>> stream) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > 32 * 1024 * 1024)
      throw const FormatException('Response too large');
    bytes.add(chunk);
  }
  return jsonDecode(utf8.decode(bytes.takeBytes()));
}

/// Only the fixed read-only query is sent to GitHub. Authentication stays out
/// of command-line arguments and provider errors never cross the dashboard.
Future<Object?> readGitHub(String repository) async {
  if (!validRepository(repository)) throw const FormatException('Repository');
  final [owner, name] = repository.split('/');
  return _githubRequest(
    [
      'graphql',
      '-f',
      'query=$summaryQuery',
      '-f',
      'owner=$owner',
      '-f',
      'name=$name',
    ],
    Uri.https('api.github.com', '/graphql'),
    body: {
      'query': summaryQuery,
      'variables': {'owner': owner, 'name': name},
    },
  );
}

/// Fixed REST resources for PR and CI observations. Never follow URLs supplied
/// by GitHub payloads or send credentials to a host selected by a caller.
Future<Object?> readGitHubResource(String resource) async {
  if (!RegExp(
    r'^repos/[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9][a-zA-Z0-9._-]*/(?:commits/[0-9a-f]{40}/check-runs[?]per_page=100|pulls/[1-9][0-9]*|actions/runs/[1-9][0-9]*(?:/attempts/[1-9][0-9]*/jobs[?]per_page=100)?|check-runs/[1-9][0-9]*/annotations[?]per_page=1)$',
  ).hasMatch(resource))
    throw const FormatException('Resource');
  return _githubRequest([
    '--method',
    'GET',
    resource,
  ], Uri.parse('https://api.github.com/$resource'));
}

/// Shared preflight for diagnostics and the authenticated GitHub client.
/// Only metadata is needed here. Token content belongs to the client.
bool validGitHubTokenFile(FileStat info) =>
    info.type == FileSystemEntityType.file &&
    info.size > 0 &&
    info.size <= 8192;

Future<Object?> _githubRequest(List<String> args, Uri uri, {Map? body}) async {
  final path = Platform.environment['FACTORY_GITHUB_TOKEN_FILE'] ?? '';
  if (path.isEmpty) {
    final child = await Process.start(
      'gh',
      ['api', '--hostname', 'github.com', ...args],
      environment: {'GH_PROMPT_DISABLED': '1', 'GH_DEBUG': ''},
    );
    try {
      final result = await Future.wait<dynamic>([
        child.exitCode,
        _boundedJson(child.stdout),
        child.stderr.drain<void>(),
        child.stdin.close(),
      ], eagerError: true).timeout(const Duration(seconds: 8));
      if (result.first != 0) throw const FormatException('GitHub CLI');
      return result[1];
    } finally {
      child.kill();
    }
  }
  final file = File(path);
  if (!validGitHubTokenFile(await file.stat()))
    throw const FormatException('Login');
  final token = (await file.readAsString()).trim();
  if (!RegExp(r'^[ -~]+$').hasMatch(token))
    throw const FormatException('Login');
  final client = HttpClient()..userAgent = 'SoftwareFactory-Desktop';
  Future<Object?> request() async {
    final req = await client.openUrl(body == null ? 'GET' : 'POST', uri);
    req.followRedirects = false;
    req.headers.set('Authorization', 'Bearer $token');
    req.headers.set('Accept', 'application/json');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    if (res.statusCode != 200)
      throw const FormatException('Provider unavailable');
    return _boundedJson(res);
  }

  try {
    return await request().timeout(const Duration(seconds: 12));
  } finally {
    client.close(force: true);
  }
}

String _string(Object? value) =>
    String.fromCharCodes((value as String).runes.take(500));
String _sha(Object? value) {
  if (value is! String || !RegExp(r'^[0-9a-f]{40}$').hasMatch(value))
    throw const FormatException('Invalid SHA');
  return value;
}

List<_Json> _nodes(dynamic data) {
  final list = data['nodes'];
  if (list is! List || list.length > 20)
    throw const FormatException('Invalid page');
  return list.cast<_Json>();
}

_Json _ticket(_Json item, bool pull) {
  if (!validGitHubId(item['number']))
    throw const FormatException('Invalid number');
  return {
    'number': item['number'],
    'title': _string(item['title']),
    'state': _string(item['state']),
    'date': _string(item['updatedAt']),
    if (pull) ...{
      'sha': _sha(item['headRefOid']),
      'draft': item['isDraft'] == true,
      'review': _string(item['reviewDecision'] ?? 'UNKNOWN'),
    },
  };
}

_Json _parse(String repo, Object? response, int? known) {
  if (response is! _Json ||
      (response['errors'] != null && response['errors'] is! List) ||
      (response['errors'] as List?)?.isNotEmpty == true)
    throw const FormatException('Partial response');
  final entry = response['data']['repository'] as _Json;
  final name = entry['nameWithOwner'] as String;
  final id = entry['databaseId'];
  if ((id != null && (!validGitHubId(id) || known != null && id != known)) ||
      name.toLowerCase() != repo.toLowerCase() &&
          (known == null ||
              known != id ||
              !validRepository(name) ||
              // Follow a rename, never a transfer to another owner.
              name.split('/').first.toLowerCase() !=
                  repo.split('/').first.toLowerCase())) {
    throw const FormatException('Unexpected repository');
  }
  if (!entry.containsKey('defaultBranchRef'))
    throw const FormatException('Missing branch');
  final branch = entry['defaultBranchRef'];
  return {
    'repository': repo,
    'canonical': name,
    'repositoryId': id,
    'branch': branch == null ? '' : _string(branch['name']),
    'pulls': [for (final n in _nodes(entry['pullRequests'])) _ticket(n, true)],
    'issues': [for (final n in _nodes(entry['issues'])) _ticket(n, false)],
    'commits': [
      if (branch != null)
        for (final n in _nodes(branch['target']['history']))
          {
            'sha': _sha(n['oid']),
            'title': _string(n['messageHeadline']),
            'date': _string(n['committedDate']),
          },
    ],
    'fetchedAt':
        '${DateTime.now().toUtc().toIso8601String().substring(0, 19)}+00:00',
    'status': 'ok',
  };
}

class GitHubView {
  GitHubView(
    Map<String, Map<String, Object?>> projects,
    Iterable<String> enabled,
    Map<String, int> ids, {
    GitHubReader reader = readGitHub,
    this.resource = readGitHubResource,
    this.countReader,
    int Function()? seconds,
  }) : _targets = {
         for (final key in enabled)
           if (projects.containsKey(key) &&
               projects[key]!['available'] != false)
             key: projects[key]!['repository'] as String,
       },
       _ids = Map.unmodifiable(ids),
       _reader = reader,
       _seconds = seconds;
  final Map<String, String> _targets;
  final Map<String, int> _ids;
  final GitHubReader _reader;
  final GitHubReader resource;
  final GitHubReader? countReader;
  bool enabled(String key) => _targets.containsKey(key);
  final int Function()? _seconds;
  final _watch = Stopwatch()..start();
  final _cache = <String, ({int until, _Json data})>{};
  final _pending = <String, Future<_Json>>{};
  int get _now => _seconds?.call() ?? _watch.elapsed.inSeconds;

  Future<_Json> get(Object? key) async {
    if (key is! String || !_targets.containsKey(key))
      return {'status': 'disabled'};
    final entry = _cache[key];
    final data =
        entry != null && entry.until > _now
            ? entry.data
            : await (_pending[key] ??= _refresh(key).whenComplete(() {
              _pending.remove(key);
            }));
    // Do not let taskId decorations or client mutations poison a cached preview.
    return jsonDecode(jsonEncode(data)) as _Json;
  }

  Future<_Json> _refresh(String key) async {
    final repo = _targets[key]!;
    late final _Json view;
    try {
      if (!validRepository(repo)) throw const FormatException();
      view = _parse(repo, await _reader(repo), _ids[key]);
    } catch (_) {
      final old = _cache[key]?.data;
      view = {
        ...?old,
        'status': old?['fetchedAt'] == null ? 'unavailable' : 'stale',
      };
    }
    _cache[key] = (until: _now + 60, data: view);
    return view;
  }
}

Map<String, int> repositoryIds(Directory root) => Map<String, int>.from(
  jsonDecode(File('${root.path}/config/github_ids.json').readAsStringSync())
      as Map,
);

/// Total counts come from GraphQL, independently of the paged detail view.
Future<Object?> _readCounts(String query) => _githubRequest(
  ['graphql', '-f', 'query=$query'],
  Uri.https('api.github.com', '/graphql'),
  body: {'query': query},
);

extension ProjectCounts on GitHubView {
  Future<Map<String, _Json>> counts(
    Iterable<String> keys, {
    GitHubReader? read,
  }) async {
    final names = keys.where(enabled).toList();
    final result = <String, _Json>{};
    for (var offset = 0; offset < names.length; offset += 12) {
      final batch = names.skip(offset).take(12).toList();
      final fields = <String>[];
      for (final (i, key) in batch.indexed) {
        final repo = _targets[key]!;
        if (!validRepository(repo)) continue;
        final [owner, name] = repo.split('/');
        fields.add(
          'p$i: repository(owner:${jsonEncode(owner)},name:${jsonEncode(name)})'
          '{ nameWithOwner databaseId isFork pullRequests(states:[OPEN]) { totalCount } issues(states:[OPEN]) { totalCount } }',
        );
      }
      if (fields.isEmpty) continue;
      try {
        final raw =
            await (read ?? countReader ?? _readCounts)(
                  'query ProjectOverview { ${fields.join(" ")} }',
                )
                as _Json;
        final errors = raw['errors'] ?? [];
        final failed = {for (final error in errors) error['path'][0]};
        for (final (i, key) in batch.indexed) {
          final alias = 'p$i';
          final node = raw['data'][alias];
          if (node == null ||
              failed.contains(alias) ||
              node['isFork'] != false ||
              node['nameWithOwner']?.toLowerCase() !=
                  _targets[key]!.toLowerCase() ||
              _ids.containsKey(key) && _ids[key] != node['databaseId'])
            continue;
          final pulls = node['pullRequests']['totalCount'],
              issues = node['issues']['totalCount'];
          if (pulls is! int || issues is! int || pulls < 0 || issues < 0)
            continue;
          result[key] = {
            'pulls': pulls,
            'issues': issues,
            'status': 'ok',
            'fetchedAt':
                DateTime.now().toUtc().toIso8601String().substring(0, 19) +
                '+00:00',
          };
        }
      } catch (_) {
        // A missing result keeps the previous timestamp and becomes stale.
      }
    }
    return result;
  }
}
