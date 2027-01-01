part of '../../lab.dart';

_Map _listing(_Map texts) {
  if (texts.containsKey('stores') && texts.containsKey('locales')) {
    return {
      for (final e in _entries(texts['stores']))
        e.key: _listing({
          for (final lang in texts['locales']) lang: e.value[lang] ?? {},
        }),
    };
  }
  return {
    for (final e in texts.entries)
      e.key: {
        'draft': e.value,
        'missing': [
          for (final field in ['name', 'short', 'description', 'notes'])
            if ((e.value[field] ?? '').trim().isEmpty) field,
        ],
      },
  };
}

Map<String, Map<String, String>> storeGroups(List entries) {
  final groups = <String, Map<String, String>>{};
  for (final [store, lang, name, hash, approved] in entries) {
    if (approved != true) continue;
    _check([store, lang].every((v) => RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(v)));
    final group = groups['$store/$lang'] ??= {};
    _check(
      name.isNotEmpty &&
          !name.contains(':') &&
          !name.contains('\\') &&
          _strings(name.split('/'))
              .every((s) => s.isNotEmpty && s != '.' && s != '..') &&
          !group.containsKey(name),
    );
    group[name] = hash;
  }
  return groups;
}

dynamic _stores(int phase, _Map a) {
  switch (phase) {
    case 451:
      return _listing(a['texts']);
    case 452:
      final List devices = a['devices'],
          locales = a['locales'],
          screens = a['screens'];
      _check(devices.length * locales.length * screens.length <= 512);
      final approved = <String, dynamic>{};
      for (final e in _entries(a['approved'])) {
        final v = e.value;
        if (v is! _Map) {
          approved[e.key] = v;
        } else if (v['private'] == false && v['approved'] == true) {
          approved[e.key] = v['fixture'];
        }
      }
      return [
        for (final device in devices)
          for (final locale in locales)
            for (final name in screens)
              if (_present(approved[name]))
                [device, locale, name, approved[name]],
      ];
    case 453:
      final [w, h, bytes] = a['size'] as List;
      final List ratio = a['ratio'], minimum = a['minimum'];
      _check([w, h, ...ratio].every((v) => v > 0));
      final orientation = (w - h) * (ratio[0] - ratio[1]) < 0;
      return {
        'version': a['version'],
        'dimensions': !orientation && w >= minimum[0] && h >= minimum[1],
        'ratio': !orientation && w * ratio[1] == h * ratio[0],
        'bytes': bytes > 0 && bytes <= a['max_bytes'],
        if (orientation) 'issue': 'orientation',
      };
    case 454:
      return [
        for (final e in _entries(a['spec']))
          if (!_equal.equals(a['images'][e.key], e.value)) e.key,
      ];
    case 455:
      final _Map hints = a['hints'], reasons = a['reasons'];
      final used = _strings(a['used']);
      final extra = _diff([...hints.keys, ...reasons.keys], used);
      final active = {
        for (final f in used)
          f: [
            if ((hints[f] ?? '').trim().isEmpty) 'hint',
            if ((reasons[f] ?? '').trim().isEmpty) 'reason',
          ],
      };
      return extra.isEmpty ? active : {'active': active, 'stale': extra};
    case 456:
      final groups = <String, List<String>>{
        for (final key in a['types']) key: [],
      };
      for (final sdk in _entries(a['sdks'])) {
        for (final key in sdk.value) {
          (groups[key] ??= []).add(sdk.key);
        }
      }
      return [
        for (final e in groups.entries)
          {
            'data': e.key,
            'declared': a['types'].contains(e.key),
            'sdks': e.value,
            'purpose': null,
            'retention': null,
          },
      ];
    case 457:
      return [
        for (final k in a['steps'])
          const {
            'reset': 'Reset synthetic data',
            'open': 'Open demo mode',
            'save': 'Save a sample note',
            'exit': 'Clear demo data',
          }[k]!,
      ];
    case 458:
      final _Map before = a['old'], after = a['new'];
      final out = <String, List>{};
      for (final lang in {...before.keys, ...after.keys}.sorted()) {
        final fields = packageChanges(
          before[lang] ?? {},
          after[lang] ?? {},
        ).keys;
        if (fields.isNotEmpty) out[lang] = fields.toList();
      }
      return out;
    case 459:
      return storeGroups(a['entries']);
    case 460:
      final version = a['version'];
      BigInt? number(dynamic v) =>
          RegExp(r'^\d+$').hasMatch('$v') ? BigInt.tryParse('$v') : null;
      bool stale(dynamic v) =>
          number(v) != null &&
          number(version) != null &&
          number(v)! < number(version)!;
      return [
        for (final r in a['items'])
          if (r[0] == version ||
              _present(r[2]) && !_present(r[3]) && stale(r[0]))
            {'question': r[1], 'decision': r[2], 'task': r[3]},
      ];
    default:
      throw const FormatException();
  }
}

String draftManifest(_Map data) => _jsonText(data);
