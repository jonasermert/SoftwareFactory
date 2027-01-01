part of '../../factory_reports.dart';

List _orders(int phase, _Map data) {
  final orders = _rows(data, 'orders'), votes = _rows(data, 'votes');
  final latest = {for (final row in orders) row['taskId']: row};
  switch (phase) {
    case 141:
    case 142:
      final spec = {
        for (final v in votes)
          if (v['stage'] == 'spec' &&
              (phase == 141 || v['verdict'] == 'approve'))
            v['sha'],
      };
      final done = {
        for (final v in votes)
          if (v['stage'] == 'review') v['sha'],
      };
      return [
        for (final e in latest.entries)
          if (phase == 141
              ? !spec.contains(e.value['sha256'])
              : spec.contains(e.value['sha256']) &&
                    !done.contains(e.value['sha256']))
            {'task': e.key, 'version': e.value['version']},
      ];
    case 143:
      final counts = _counts([
        for (final v in votes)
          if (v['verdict'] == 'revise') (v['task'], v['version'], v['stage']),
      ]);
      return [
        for (final e in counts.entries)
          {
            'task': e.key.$1,
            'version': e.key.$2,
            'stage': e.key.$3,
            'count': e.value,
          },
      ];
    case 144:
      final events = <(dynamic, dynamic), Map<String, DateTime>>{};
      for (final v in votes) {
        (events[(v['task'], v['version'])] ??= {})[v['stage']] = DateTime.parse(
          v['created'],
        );
      }
      return [
        for (final e in events.entries)
          if (e.value.containsKey('review') && e.value.containsKey('spec'))
            {
              'task': e.key.$1,
              'version': e.key.$2,
              'seconds':
                  e.value['review']!
                      .difference(e.value['spec']!)
                      .inMicroseconds /
                  1000000,
            },
      ];
    case 145:
      final result = [];
      for (final vote in votes) {
        final ref = "${vote['task']}/v${vote['version']}",
            author = data['authors']?[ref];
        if (!populated(author) || author == vote['actor'])
          result.add({
            'ref': ref,
            'stage': vote['stage'],
            'reason': !populated(author)
                ? 'Author is missing'
                : 'Examining self-decision',
          });
      }
      return result;
    case 146:
      return [
        for (final v in votes)
          if (v['stage'] == 'review' &&
              v['verdict'] == 'approve' &&
              v['evidence'].trim().isEmpty)
            {'task': v['task'], 'version': v['version']},
      ];
    case 147:
      final revisions = {
        for (final t in _rows(data, 'tasks')) t['id']: t['revision'],
      };
      return [
        for (final e in latest.entries)
          if (e.value['taskRevision'] != revisions[e.key])
            {
              'task': e.key,
              'exported': e.value['taskRevision'],
              'current': revisions[e.key],
            },
      ];
    case 148:
      return [
        for (final v in votes)
          if (v['verdict'] == 'approve' &&
              latest.containsKey(v['task']) &&
              latest[v['task']]!['commit'] != v['head'])
            {
              'task': v['task'],
              'reviewed': v['head'],
              'current': latest[v['task']]!['commit'],
            },
      ];
    case 149:
      final previous = <dynamic, _Map>{}, changes = <String>[];
      for (final row in orders) {
        final id = row['taskId'], old = previous[id];
        if (old != null) {
          for (final k in ['criteria', 'limits', 'scope', 'tests']) {
            if (!const DeepCollectionEquality().equals(row[k], old[k]))
              changes.add(k);
          }
        }
        previous[id] = row;
      }
      return [
        for (final e in _common(changes)) {'field': e.key, 'changes': e.value},
      ];
    default:
      final groups = groupBy(latest.keys, (k) => latest[k]!['issue']);
      return [
        for (final e in groups.entries)
          if (e.value.length > 1) {'issue': e.key, 'tasks': e.value..sort()},
      ];
  }
}
