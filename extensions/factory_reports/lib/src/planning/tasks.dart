part of '../../factory_reports.dart';

List _tasks(int phase, _Map data) {
  final tasks = _rows(data, 'tasks');
  bool active(_Map row) => row['state'] != 'done' && row['archived'] == false;
  final open = tasks.where(active).toList();
  final byId = {for (final row in open) row['id']: row};
  switch (phase) {
    case 101:
      const order = ['critical', 'high', 'normal', 'low'];
      // The reference ranks all tasks before filtering. A singleton never
      // reaches the sort comparator, so check the entire snapshot here.
      if (tasks.any((task) => !order.contains(task['priority']))) {
        throw const FormatException('Unknown task priority');
      }
      open.sort((a, b) {
        final delta =
            order.indexOf(a['priority']) - order.indexOf(b['priority']);
        return delta != 0 ? delta : a['id'].compareTo(b['id']);
      });
      return [
        for (final task in open)
          if (!populated(task['checklist']))
            {'task': task['id'], 'priority': task['priority']},
      ];
    case 102:
      final result = [];
      for (final task in open) {
        final found = <int>{};
        final stack = List<int>.from(task['dependsOn']);
        while (stack.isNotEmpty) {
          final id = stack.removeLast();
          if (byId.containsKey(id) && found.add(id))
            stack.addAll(List<int>.from(byId[id]!['dependsOn']));
        }
        if (found.isNotEmpty)
          result.add({'task': task['id'], 'waiting': found.toList()..sort()});
      }
      return result;
    case 103:
      final paths = <int, List<int>>{};
      final waiting = <int, Set<int>>{};
      final followers = <int, List<int>>{};
      for (final row in open) {
        final int id = row['id'];
        final deps = (row['dependsOn'] as List)
            .cast<int>()
            .where(byId.containsKey)
            .toSet();
        waiting[id] = deps;
        for (final parent in deps) {
          (followers[parent] ??= []).add(id);
        }
      }
      final ready = [
        for (final entry in waiting.entries)
          if (entry.value.isEmpty) entry.key,
      ];
      var longest = <int>[];
      for (int i = 0; i < ready.length; i++) {
        final id = ready[i];
        var best = <int>[];
        for (final parent in byId[id]!['dependsOn']) {
          final path = paths[parent];
          if (path != null && path.length > best.length) best = path;
        }
        final path = paths[id] = [...best, id];
        if (path.length > longest.length) longest = path;
        for (final child in followers[id] ?? const <int>[]) {
          if ((waiting[child]!..remove(id)).isEmpty) ready.add(child);
        }
      }
      if (paths.length != open.length) return ['Cycle · No robust order'];
      return [if (longest.isNotEmpty) longest];
    case 104:
      final counts = _common([
        for (final row in open)
          ...(row['dependsOn'] as List).toSet().where(byId.containsKey),
      ]);
      return [
        for (final e in counts)
          if (e.value > 1) {'task': e.key, 'waiting': e.value},
      ];
    case 105:
      final groups = <String, List>{};
      final String today = data['today'];
      for (final row in open) {
        final String due = row['due'];
        if (due.isNotEmpty && due.compareTo(today) < 0) {
          (groups[row['priority']] ??= []).add({
            'task': row['id'],
            'days': DateTime.parse('${today}T00:00Z')
                .difference(DateTime.parse('${due}T00:00Z'))
                .inDays,
          });
        }
      }
      return [
        for (final k in groups.keys.sorted())
          {'priority': k, 'tasks': groups[k]},
      ];
    case 106:
      final workers = _common([
        for (final t in open)
          if (t['state'] == 'doing')
            populated(t['agent']) ? t['agent'] : 'Not allocated',
      ]);
      return [
        for (final e in workers) {'worker': e.key, 'count': e.value},
      ];
    case 107:
      return [
        for (final e in _common(open.map((r) => r['milestone'])))
          {
            'sprint': populated(e.key) ? e.key : 'Backlog',
            'remaining': e.value,
          },
      ];
    case 108:
      final groups = groupBy(
        tasks.where((t) => !t['archived']),
        (r) => _caseFold(r['title']).trim().replaceAll(RegExp(r'\s+'), ' '),
      );
      return [
        for (final group in groups.values)
          if (group.length > 1)
            {
              'cards': [for (final t in group) t['id']],
            },
      ];
    case 109:
      final rows = [];
      for (final row in tasks.where((t) => t['state'] == 'done')) {
        final missing = [
          for (final (i, entry) in (row['checklist'] as List).indexed)
            if (!entry['done']) i + 1,
        ];
        if (missing.isNotEmpty)
          rows.add({'task': row['id'], 'unchecked': missing});
      }
      return rows;
    default:
      final done = {
        for (final t in tasks)
          if (t['state'] == 'done') t['id'],
      };
      return open.map((t) {
        final missing = [
          for (final k in ['description', 'checklist'])
            if (!populated(t[k])) k,
        ];
        final deps =
            (t['dependsOn'] as List)
                .cast<int>()
                .whereNot(done.contains)
                .toSet()
                .toList()
              ..sort();
        return {
          'task': t['id'],
          'missing': missing,
          'waiting': deps,
          'ready': deps.isEmpty && missing.isEmpty,
        };
      }).toList();
  }
}
