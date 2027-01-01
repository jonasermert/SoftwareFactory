part of '../../factory_server.dart';

typedef PullRequestReader = Future<RowData> Function(RowData item);

void _campaign(bool ok, String message) {
  if (!ok) throw FormatException(message);
}

class Campaigns {
  Campaigns(this.catalog);
  final Map<String, RowData> catalog;
  List<RowData> plan(File manifest) {
    final data = jsonDecode(jsonEncode(loadYaml(manifest.readAsStringSync())));
    _campaign(
      data is RowData &&
          const SetEquality().equals(data.keys.toSet(), {
            'id',
            'contract',
            'changes',
          }),
      'ID, contract and changes required',
    );
    final name = data['id'], changes = data['changes'];
    _campaign(
      name is String && RegExp(r'^[a-z][a-z0-9-]{0,47}$').hasMatch(name),
      'Invalid campaign ID',
    );
    _campaign(
      data['contract'] is String && data['contract'].trim().isNotEmpty,
      'Empty contract',
    );
    _campaign(
      changes is List && changes.length >= 2,
      'At least two project changes required',
    );
    final items = <String, RowData>{};
    final successors = <String, List<String>>{};
    final counts = <String, int>{};
    for (final entry in changes) {
      _campaign(
        entry is RowData &&
            entry.keys.toSet().containsAll(['project', 'scope', 'after']),
        'Project, scope and predecessor required',
      );
      _campaign(
        entry.keys.every(
          {
            'project',
            'scope',
            'after',
            'pr',
            'report',
            'base',
            'issue',
            'spec',
          }.contains,
        ),
        'Unknown field',
      );
      final key = entry['project'];
      final profile = catalog[key];
      _campaign(profile != null, 'Project is not registered');
      _campaign(
        !items.containsKey(key) &&
            entry['scope'] is String &&
            entry['scope'].trim().isNotEmpty,
        'Project duplicate or missing scope',
      );
      final deps = entry['after'];
      _campaign(
        deps is List &&
            deps.every((e) => e is String) &&
            deps.length == deps.toSet().length,
        'Invalid predecessor list',
      );
      for (final k in ['pr', 'issue']) {
        _campaign(
          !entry.containsKey(k) || entry[k] is int && entry[k] > 0,
          'Invalid $k number',
        );
      }
      _campaign(
        !entry.containsKey('spec') ||
            entry['spec'] is String &&
                RegExp(r'^[0-9a-f]{40}$').hasMatch(entry['spec']),
        'Invalid Spec-SHA',
      );
      _campaign(
        !entry.containsKey('report') || entry['report'] is String,
        'Invalid reporting path',
      );
      _campaign(
        !entry.containsKey('base') ||
            entry['base'] is String && entry['base'].isNotEmpty,
        'Invalid branch',
      );
      items[key] = {
        ...entry,
        'repository': profile!['repository'],
        'type': profile['type'],
        'base': entry['base'] ?? 'main',
        'branch': 'factory/$name-$key',
        'id': name,
        'contract': data['contract'],
      };
      successors.putIfAbsent(key, () => []);
      counts[key] = deps.length;
      for (final dep in deps) {
        (successors[dep] ??= []).add(key);
      }
    }
    _campaign(successors.keys.every(items.containsKey), 'Unknown predecessor');
    // Match graphlib's insertion and per-generation ordering. It contributes
    // to the persisted pilot binding as well as the visible execution order.
    final ready = successors.keys.where((key) => counts[key] == 0).toList();
    for (var i = 0; i < ready.length; i++) {
      for (final child in successors[ready[i]]!) {
        counts[child] = counts[child]! - 1;
        if (counts[child] == 0) ready.add(child);
      }
    }
    _campaign(ready.length == items.length, 'Cycle in campaign');
    return [for (final key in ready) items[key]!];
  }

  String spec(RowData item) {
    final deps = item['after'] as List;
    return '# ${item["id"]} · ${item["project"]}\n\n## Shared requirements\n\n${item["contract"]}\n\n'
        '## Local scope\n\n${item["scope"]}\n\n## Handoff\n\nPredecessors: ${deps.isEmpty ? "None" : deps.join(", ")}\n\n'
        '- [ ] Contract and specific Spec-SHA released\n'
        '- [ ] Acceptance criteria and regression tests demonstrated\n'
        '- [ ] Report for current HEAD and independent review available\n'
        '- [ ] All predecessors merged in the intended target branch\n';
  }

  Future<RowData> stage(RowData item, Directory checkout, Directory out) async {
    final root = Directory(checkout.resolveSymbolicLinksSync());
    final identity = await identifyDartCheckout(
      root,
      catalog[item['project']]!,
    );
    _campaign(
      (await checkoutGit(root, ['status', '--porcelain'])).isEmpty &&
          await checkoutGit(root, ['branch', '--show-current']) == item['base'],
      'Use clean checkout in the intended base branch',
    );
    final folder = p.join(
      out.absolute.parent.resolveSymbolicLinksSync(),
      p.basename(out.path),
    );
    _campaign(
      FileSystemEntity.typeSync(folder, followLinks: false) ==
              FileSystemEntityType.notFound &&
          !p.isWithin(root.path, folder),
      'New work directory required outside of checkout',
    );
    File target(String dir) {
      var path = dir;
      for (final part in ['docs', 'specs', '${item["id"]}.md']) {
        path = p.join(path, part);
        _campaign(
          !FileSystemEntity.isLinkSync(path),
          'Specification already exists or path is linked',
        );
      }
      _campaign(
        !File(path).existsSync(),
        'Specification already exists or path is linked',
      );
      return File(path);
    }

    target(root.path);
    await checkoutGit(root, [
      'worktree',
      'add',
      '-b',
      item['branch'],
      folder,
      identity['head'] as String,
    ]);
    final file = target(folder);
    file.parent.createSync(recursive: true);
    _campaign(
      p.isWithin(folder, file.parent.resolveSymbolicLinksSync()),
      'Uncertain destination path',
    );
    file
      ..createSync(exclusive: true)
      ..writeAsStringSync(spec(item));
    return {
      'branch': item['branch'],
      'spec': file.path,
      'base_sha': identity['head'],
    };
  }

  static Future<RowData> _github(List<String> args) async {
    final child = await Process.start(
      'gh',
      args,
      environment: {'GH_PROMPT_DISABLED': '1'},
    );
    unawaited(child.stdin.close());
    try {
      final result = await Future.wait<dynamic>([
        child.exitCode,
        child.stdout.transform(utf8.decoder).join(),
        child.stderr.drain<void>(),
      ]).timeout(const Duration(seconds: 15));
      _campaign(result.first == 0, 'GitHub request failed');
      return jsonDecode(result[1]) as RowData;
    } finally {
      child.kill();
    }
  }

  static Future<RowData> lookup(RowData item) => _github([
    'pr',
    'view',
    '${item["pr"]}',
    '--repo',
    item['repository'],
    '--json',
    'number,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,reviews,reviewDecision,url,author,body,commits,mergedAt,files',
  ]);
  static Future<RowData> fetch(RowData item) async {
    final pr = await lookup(item);
    final repo = item['repository'];
    Future<RowData> api(String path) =>
        _github(['api', '--hostname', 'github.com', 'repos/$repo/$path']);
    final issue = await api('issues/${item["issue"]}');
    _campaign(
      !issue.containsKey('pull_request') &&
          issue['html_url'] ==
              'https://github.com/$repo/issues/${item["issue"]}',
      'Issue missing',
    );
    Future<String> blob(String sha) async {
      _campaign(RegExp(r'^[0-9a-f]{40}$').hasMatch(sha), 'Invalid SHA');
      final file = await api('contents/docs/specs/${item["id"]}.md?ref=$sha');
      _campaign(
        file['type'] == 'file' &&
            file['sha'] is String &&
            file['sha'].isNotEmpty,
        'Spec missing',
      );
      return file['sha'];
    }

    final expected = await blob(item['spec']);
    if (pr['headRefOid'] != item['spec'] &&
        expected != await blob(pr['headRefOid']))
      pr['files'] = [];
    return pr;
  }

  bool matches(RowData item, RowData pr) =>
      pr['number'] == item['pr'] &&
      pr['isCrossRepository'] == false &&
      pr['baseRefName'] == item['base'] &&
      pr['headRefName'] == item['branch'];
  String readiness(RowData item, RowData pr, Object? report) {
    if (!matches(item, pr)) return 'wrong-target';
    final head = pr['headRefOid'];
    if (pr['state'] == 'MERGED') return 'merged';
    if (pr['state'] != 'OPEN' || pr['isDraft'] != false)
      return 'closed-or-draft';
    if (['CHANGES_REQUESTED', 'REVIEW_REQUIRED'].contains(pr['reviewDecision']))
      return 'review-required';
    final latest = <String, RowData>{};
    for (final r in pr['reviews']) {
      if (['APPROVED', 'CHANGES_REQUESTED', 'DISMISSED'].contains(r['state']))
        latest[r['author']['login']] = r;
    }
    if (latest.values.any((r) => r['state'] == 'CHANGES_REQUESTED') ||
        !latest.values.any(
          (r) => r['state'] == 'APPROVED' && r['commit']?['oid'] == head,
        ))
      return 'review-required';
    try {
      requireReleaseEvidence(report, item['project'], {
        ...item,
        'head': head,
      }, catalog[item['project']]!);
    } catch (_) {
      return 'report-required';
    }
    return 'ready-for-human';
  }

  Object? report(RowData item, Directory folder, {bool pilot = false}) {
    if (item['report'] == null || item['report'] == '') return {};
    final root = folder.resolveSymbolicLinksSync();
    final file = File(p.normalize(p.join(root, item['report'])));
    final path = file.existsSync()
        ? file.resolveSymbolicLinksSync()
        : file.path;
    _campaign(p.isWithin(root, path), 'Reports must be in the manifest folder');
    if (!file.existsSync() || pilot && file.lengthSync() > 2000000) return {};
    return jsonDecode(file.readAsStringSync());
  }

  Future<RowData> status(
    List<RowData> items,
    Directory folder, {
    PullRequestReader reader = lookup,
  }) async {
    final results = <String, dynamic>{};
    for (final item in items) {
      final pending = [
        for (final dep in item['after'])
          if (results[dep]['status'] != 'merged') dep,
      ];
      final row = <String, dynamic>{'waiting_for': pending, 'status': 'no-pr'};
      if (item.containsKey('pr')) {
        final pr = await reader(item);
        var state = readiness(item, pr, report(item, folder));
        if (pending.isNotEmpty && state != 'wrong-target')
          state = state == 'merged' ? 'order-violation' : 'waiting';
        row.addAll({
          'status': state,
          'head': pr['headRefOid'],
          'url': pr['url'],
        });
      }
      results[item['project']] = row;
    }
    return results;
  }

  Future<Object> command(List<String> args) async {
    final parser = ArgParser()
      ..addOption('checkout')
      ..addOption('project')
      ..addOption('out');
    final options = parser.parse(args);
    _campaign(options.rest.length == 2, 'Action and manifest required');
    final file = File(options.rest.last);
    final items = plan(file);
    switch (options.rest.first) {
      case 'plan':
        return items;
      case 'status':
        return status(items, file.parent);
      case 'stage':
        final target = items.firstWhereOrNull(
          (item) => item['project'] == options['project'],
        );
        _campaign(
          target != null &&
              options['checkout'] != null &&
              options['out'] != null,
          'stage requires --project, --checkout and --out',
        );
        return stage(
          target!,
          Directory(options['checkout']),
          Directory(options['out']),
        );
      default:
        throw const FormatException('Unknown action');
    }
  }
}
