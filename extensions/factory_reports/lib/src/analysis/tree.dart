part of '../../factory_reports.dart';

List _tree(int phase, _Map data) {
  final files = (data['files'] as Map? ?? {}).cast<String, dynamic>();
  final paths = files.keys;
  switch (phase) {
    case 181:
    case 182:
      final grouped = groupBy(paths, phase == 181 ? _caseFold : unicode.nfc);
      return [
        for (final group in grouped.values)
          if (group.length > 1) group.sorted(),
      ];
    case 183:
      final device = RegExp(
        r'^(?:con|prn|aux|nul|com[1-9]|lpt[1-9])$',
        caseSensitive: false,
      );
      return [
        for (final path in paths)
          for (final segment in path.split('/'))
            if (device.hasMatch(segment.split('.').first.trim()) ||
                segment.endsWith(' ') ||
                segment.endsWith('.'))
              {'path': path, 'segment': segment},
      ];
    case 184:
      final sorted = paths.sorted(
        (a, b) => _cmp([-a.runes.length, a], [-b.runes.length, b]),
      );
      return [
        for (final (i, path) in sorted.indexed)
          if (i < 10 || path.runes.length > 200)
            {
              'path': path,
              'length': path.runes.length,
              'risk': path.runes.length > 200,
            },
      ];
    case 185:
      const areas = {'build', '.dart_tool', '.gradle', 'node_modules'};
      final folders = <String>[];
      for (final path in paths) {
        final parts = path.split('/')..removeLast();
        final index = parts.indexWhere(areas.contains);
        if (index >= 0) folders.add(parts.take(index + 1).join('/'));
      }
      return [
        for (final e in _common(folders)) {'folder': e.key, 'files': e.value},
      ];
    case 186:
      final out = [
        for (final entry in files.entries)
          if (entry.value['size'] > 5 * 1024 * 1024)
            {'path': entry.key, 'bytes': entry.value['size']},
      ];
      mergeSort(out, compare: (a, b) => b['bytes'].compareTo(a['bytes']));
      return out;
    case 187:
      final media = RegExp(
        r'\.(png|jpeg|jpg|webp|gif|ttf|otf|woff2)$',
        caseSensitive: false,
      );
      final groups = groupBy(
        paths.where(media.hasMatch),
        (k) => files[k]['oid'],
      );
      return [
        for (final group in groups.values)
          if (group.length > 1)
            {
              'paths': group.sorted(),
              'redundantBytes': (group.length - 1) * files[group.first]['size'],
            },
      ];
    case 188:
      return paths.where((k) => files[k]['mode'] == '120000').sorted();
    case 189:
      final links = paths.where((k) => files[k]['mode'] == '160000').sorted();
      final manifest = files['.gitmodules'];
      if (links.isEmpty && !populated(manifest)) return [];
      return [
        {
          'entries': links,
          'manifest': manifest?['mode'] == '100644',
          'status': populated(manifest) && links.isNotEmpty
              ? 'Checking for assignment manually'
              : 'Not allocated',
        },
      ];
    case 190:
      final totals = <String, int>{}, counts = <String, int>{};
      for (final e in files.entries) {
        final ext = p.posix.extension(e.key).toLowerCase();
        final k = ext.isEmpty || ext == '.' ? 'Without ending' : ext;
        totals[k] = (totals[k] ?? 0) + (e.value['size'] as int);
        counts[k] = (counts[k] ?? 0) + 1;
      }
      final bytes = totals.values.sum;
      final entries = totals.entries.toList();
      mergeSort(entries, compare: (a, b) => b.value.compareTo(a.value));
      return [
        for (final e in entries)
          {
            'extension': e.key,
            'count': counts[e.key],
            'bytes': e.value,
            'percent': bytes == 0 ? null : _round(100 * e.value / bytes),
          },
      ];
  }
  throw const FormatException('Unknown tree rule');
}
