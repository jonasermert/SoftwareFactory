import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:factory_core/factory_core.dart';
import 'package:yaml/yaml.dart';

import 'desktop_provider.dart';

typedef _Map = Map<String, dynamic>;
typedef CatalogResult = ({Map<String, _Map> projects, _Map cache, _Map counts});

void _complete(bool ok) {
  if (!ok) throw const ProviderProblem('incomplete');
}

/// An organization repository counts when the person may write to it.
bool _organization(_Map item) =>
    item['owner']['type'] == 'Organization' &&
    item['permissions'] is Map &&
    item['permissions']['push'] == true;

/// Personal repositories and those of organizations the person works in.
/// Repositories of other people stay out, even with an invitation.
Future<List<_Map>> ownerProjects(
  DesktopClient client, {
  void Function()? guard,
}) async {
  final owner = (await client.verify()).toLowerCase();
  final seen = <int>{}, rows = <_Map>[];
  for (var page = 1; page <= 100; page++) {
    guard?.call();
    final items = await client.api(
      'user/repos?affiliation=owner,organization_member&visibility=all&sort=full_name&direction=asc&per_page=100&page=$page',
    );
    _complete(items is List && items.length <= 100);
    for (final item in items) {
      if (item['fork'] != false ||
          item['owner']['login'].toLowerCase() != owner && !_organization(item))
        continue;
      _complete(
        validGitHubId(item['id']) &&
            seen.add(item['id']) &&
            item['name'] is String &&
            RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(item['name']) &&
            !['.', '..'].contains(item['name']),
      );
      rows.add(item);
    }
    if (items.length < 100) return rows;
  }
  throw const ProviderProblem('incomplete');
}

String _fullName(_Map repo) => "${repo['owner']['login']}/${repo['name']}";

/// A readable key, or one derived from the immutable ID when it is taken.
String projectKey(String name, int id, bool Function(String) taken) {
  var key = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  if (key.isEmpty) key = 'flutter';
  if (taken(key)) key = 'gh-$id';
  while (taken(key)) {
    key = 'gh-$key';
  }
  return key;
}

bool _validDir(Object? path) =>
    path == '.' ||
    path is String &&
        RegExp(r'^[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*$').hasMatch(path);
bool _validName(Object? name) =>
    name is String && RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name);

Future<_Map?> inspectFlutterManifest(
  DesktopClient client,
  _Map repo, {
  void Function()? guard,
}) async {
  final base = 'repos/${_fullName(repo)}/git';
  final ref = Uri.encodeComponent(repo['default_branch']);
  _complete(ref.isNotEmpty && ref != '.' && ref != '..');
  final tree = await client.api('$base/trees/$ref?recursive=1');
  if (tree['truncated'] != false) throw const ProviderProblem('truncated');
  final blobs = <String, _Map>{
    for (final entry in tree['tree'])
      if (entry['type'] == 'blob' && entry['mode'] != '120000')
        entry['path']: entry,
  };
  final candidates = <(int, int, int, int, String, String)>[];
  for (final entry in blobs.entries) {
    final parts = entry.key.split('/');
    final digest = entry.value['sha'];
    if (parts.last != 'pubspec.yaml' ||
        parts.any(
          (v) =>
              v.startsWith('.') ||
              ['build', 'vendor', 'node_modules'].contains(v),
        ) ||
        digest is! String ||
        !RegExp(r'^[a-f0-9]{40}$').hasMatch(digest) ||
        (entry.value['size'] ?? 0) > 262144)
      continue;
    final dir = parts.length == 1
        ? '.'
        : parts.sublist(0, parts.length - 1).join('/');
    if (!_validDir(dir)) continue;
    final app = blobs.containsKey(
      entry.key.replaceFirst(RegExp(r'pubspec\.yaml$'), 'lib/main.dart'),
    );
    candidates.add((
      parts.any(['example', 'examples'].contains) ? 1 : 0,
      parts.length == 1 ? 0 : 1,
      app ? 0 : 1,
      parts.length,
      dir,
      digest,
    ));
  }
  candidates.sort((a, b) {
    for (final order in [
      a.$1 - b.$1,
      a.$2 - b.$2,
      a.$3 - b.$3,
      a.$4 - b.$4,
      a.$5.compareTo(b.$5),
    ]) {
      if (order != 0) return order;
    }
    return 0;
  });
  for (final (_, _, package, _, directory, sha) in candidates) {
    guard?.call();
    final blob = await client.api('$base/blobs/$sha');
    _complete(blob['sha'] == sha && blob['encoding'] == 'base64');
    try {
      final String content = blob['content'];
      if (content.length > 400000) continue;
      final bytes = base64Decode(content.replaceAll(RegExp(r'[\r\n]'), ''));
      if (bytes.length > 262144) continue;
      final manifest = loadYaml(utf8.decode(bytes));
      final name = manifest['name'];
      if (manifest['dependencies']['flutter']['sdk'] == 'flutter' &&
          _validName(name)) {
        return {
          'type': package == 1 ? 'flutter-package' : 'flutter-app',
          'name': name,
          'directory': directory,
        };
      }
    } catch (_) {
      // A repository can contain unrelated or malformed example manifests.
      continue;
    }
  }
  return null;
}

Future<CatalogResult> reconcileGithub(
  DesktopClient client,
  Map<String, _Map> previous,
  _Map cache,
  void Function(int, int) report, {
  void Function()? guard,
  bool Function(String)? taken,
}) async {
  final repos = await ownerProjects(client, guard: guard);
  final projects = <String, _Map>{
    for (final e in previous.entries) e.key: {...e.value, 'available': false},
  };
  final keys = {for (final e in previous.entries) e.value['id']: e.key};
  final next = <String, dynamic>{};
  var added = 0, renamed = 0, active = 0, skipped = 0;
  final changes = <String>[];
  for (final (index, repo) in repos.indexed) {
    report(index + 1, repos.length);
    final id = repo['id'];
    var key = keys[id];
    final full = _fullName(repo);
    final signature = [repo['default_branch'], repo['pushed_at'], full];
    final old = cache['$id'];
    if (key != null && projects[key]!['type'] == 'warp-factory') {
      projects[key]!.addAll({'available': true, 'repository': full});
      continue;
    }
    _Map? profile;
    try {
      if (signature[1] != null &&
          old is _Map &&
          old.containsKey('profile') &&
          const DeepCollectionEquality().equals(old['signature'], signature)) {
        profile = old['profile'];
      } else if (repo['pushed_at'] != null || repo['size'] != 0) {
        profile = await inspectFlutterManifest(client, repo, guard: guard);
      }
    } on ProviderProblem catch (e) {
      if (!['missing', 'empty', 'truncated'].contains(e.code)) rethrow;
      skipped++;
      continue;
    }
    if (profile != null) {
      _complete(
        _validName(profile['name']) &&
            _validDir(profile['directory']) &&
            ['flutter-app', 'flutter-package'].contains(profile['type']),
      );
      profile = {
        for (final k in ['name', 'directory', 'type']) k: profile[k],
      };
    }
    next['$id'] = {'signature': signature, 'profile': profile};
    if (profile == null) continue;
    if (key == null) {
      key = projectKey(
        repo['name'],
        id,
        (k) => projects.containsKey(k) || (taken?.call(k) ?? false),
      );
      added++;
      changes.add('+ $full');
    } else if (previous[key]!['repository'] != full) {
      renamed++;
      changes.add('${previous[key]!['repository']} → $full');
    }
    _complete(repo['private'] is bool && (repo['archived'] ?? false) is bool);
    projects[key] = {
      ...?previous[key],
      ...profile,
      'id': id,
      'repository': full,
      'private': repo['private'],
      'available': true,
      'archived': repo['archived'] ?? false,
      'organization': _organization(repo),
    };
    active++;
  }
  final absent = projects.entries.where((e) => e.value['available'] == false);
  for (final entry in absent) {
    if (previous[entry.key]?['available'] != false)
      changes.add('? ${entry.value['repository']}');
  }
  return (
    projects: projects,
    cache: next,
    counts: <String, dynamic>{
      'added': added,
      'renamed': renamed,
      'skipped': skipped,
      'missing': absent.length,
      'active': active,
      'scanned': repos.length,
      'changes': changes,
    },
  );
}
