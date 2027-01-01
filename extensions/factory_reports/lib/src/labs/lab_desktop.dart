part of '../../lab.dart';

_Map _dialog(dynamic content, String save, bool cancel) {
  final String filename = content is _Map ? content['name'] : 'sample.txt';
  final String text = content is _Map ? content['text'] : content;
  _check(
    filename.isNotEmpty &&
        !['.', '..'].contains(filename) &&
        !RegExp(r'[/\\:\x00]').hasMatch(filename),
  );
  if (Platform.isWindows) {
    _check(
      !filename.endsWith('.') &&
          !filename.endsWith(' ') &&
          !RegExp(
            r'^(con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³])\s*(\.|$)',
            caseSensitive: false,
          ).hasMatch(filename),
    );
  }
  final folder = Directory.systemTemp.createTempSync('factory-dialog-');
  try {
    final file = File(p.join(folder.path, filename));
    file.createSync(exclusive: true);
    String read() => file.readAsStringSync().replaceAll(RegExp(r'\r\n?'), '\n');
    file.writeAsStringSync(text);
    final opened = read();
    if (!cancel) file.writeAsStringSync(save);
    return {'opened': opened, 'after': read()};
  } finally {
    folder.deleteSync(recursive: true);
  }
}

List _badLinks(String base, List<String> links, List files) {
  _check(
    base.startsWith('/') &&
        base.endsWith('/') &&
        !base.contains('..') &&
        !base.contains('//'),
  );
  final start = Uri.parse('https://localhost$base');
  final bad = <String>[];
  for (final link in links) {
    try {
      final ref = Uri.decodeComponent(link);
      final target = start.resolve(ref);
      final path = Uri.decodeFull(target.path);
      if (target.scheme != 'https' ||
          target.authority != 'localhost' ||
          !path.startsWith(base) ||
          !files.contains(path.substring(base.length)))
        bad.add(link);
    } on FormatException {
      bad.add(link);
    }
  }
  return bad;
}

dynamic _desktop(int phase, _Map a) {
  switch (phase) {
    case 351:
      final flags = a['flags'];
      const targets = ['js', 'wasm'];
      return {
        'flags': flags is _Map ? flags['args'] : flags,
        'outputs': {
          for (final ext in targets)
            ext: [
              for (final f in a['files'])
                if (f.endsWith('.$ext')) f,
            ],
        },
        if (flags is _Map)
          'skipped': {
            for (final ext in targets)
              if (!flags['supported'].contains(ext)) ext: 'unsupported',
          },
      };
    case 352:
      return {
        for (final e in _entries(a['profiles']))
          if (e.value[0] <= e.value[1] && e.value[1] <= e.value[2])
            e.key: {
              'load_ms': e.value[1] - e.value[0],
              'interactive_ms': e.value[2] - e.value[0],
              'bytes': (e.value[3] as List).cast<num>().sum,
            },
      };
    case 353:
      return _badLinks(a['base'], _strings(a['links']), a['files']);
    case 354:
      final _Map previous = a['previous'],
          current = a['current'],
          observed = a['observed'];
      return {...previous.keys, ...current.keys}
          .where(
            (key) =>
                current.containsKey(key) != observed.containsKey(key) ||
                !_equal.equals(current[key], observed[key]),
          )
          .sorted();
    case 355:
      return _dialog(a['content'], a['save'], a['cancel']);
    case 356:
      final List monitors = a['monitors'];
      _check(
        monitors.isNotEmpty &&
            monitors.every(
              (r) => r.length == 5 && r[2] > 0 && r[3] > 0 && r[4] > 0,
            ),
      );
      final [x, y] = a['point'] as List;
      return monitors.any(
            (r) =>
                r[0] <= x &&
                x < r[0] + r[2] / r[4] &&
                r[1] <= y &&
                y < r[1] + r[3] / r[4],
          )
          ? a['point']
          : monitors.first.sublist(0, 2);
    case 357:
      final editing = _strings(a['editing'])
          .map((s) => s.toLowerCase())
          .toSet();
      return [
        for (final key in _strings(a['shortcuts']))
          if (a['focus'] && editing.contains(key.toLowerCase())) key,
      ];
    case 358:
      final steps = [], failures = [];
      for (final row in a['events']) {
        final name = row[0];
        steps.add(name);
        if (row[1] is! int || row[1] != 0) failures.add(name);
        if (name == 'update' &&
            (row.length != 4 ||
                row[2] == null ||
                row[2] == '' ||
                !_equal.equals(row[2], row[3])) &&
            !failures.contains(name))
          failures.add(name);
      }
      return {
        'complete':
            a['isolated'] == true &&
            _equal.equals(steps, ['install', 'update', 'remove']) &&
            failures.isEmpty,
        'failures': failures,
      };
    case 359:
      final String text = a['desktop'];
      final lines = _lines(text);
      return {
        'missing': _diff(a['required'], a['libraries']),
        'desktop':
            text.startsWith('[Desktop Entry]') &&
            lines.contains('Type=Application') &&
            lines.any(
              (s) => s.startsWith('Exec=') && s.substring(5).trim().isNotEmpty,
            ),
      };
    case 360:
      bool match(List row, String key, dynamic expected) {
        final _Map actual = row[1];
        return _equal.equals(row[0], a['fixture']) &&
            actual.containsKey(key) &&
            actual[key].runtimeType == expected.runtimeType &&
            _equal.equals(actual[key], expected);
      }
      return {
        for (final row in _entries(a['results']))
          row.key: [
            for (final field in _entries(a['expected']))
              if (!match(row.value, field.key, field.value)) field.key,
          ],
      };
    default:
      throw const FormatException();
  }
}
