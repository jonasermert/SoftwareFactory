part of '../../lab.dart';

_Map _arbArguments(_Map arb, String key) {
  final _Map declared = arb['@$key']?['placeholders'] ?? <String, dynamic>{};
  final used = {
    for (final match in RegExp(
      r'\{([A-Za-z_][\p{L}\p{N}_]*)\s*(?=[,}])',
      unicode: true,
    ).allMatches(arb[key] ?? ''))
      match[1]!,
  };
  return {
    for (final name in {...declared.keys, ...used})
      name: {'type': declared[name]?['type'], 'used': used.contains(name)},
  };
}

bool _strongRight(int rune) {
  var low = 0, high = _rightToLeftRanges.length;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    final (start, end) = _rightToLeftRanges[mid];
    if (rune < start) {
      high = mid;
    } else if (rune > end) {
      low = mid + 1;
    } else {
      return true;
    }
  }
  return false;
}

/// Return Unicode scalar offsets, never literal numbers or message contents.
_Map directionChecks(_Map sample) {
  final String text = sample['text'];
  _check(text.isNotEmpty);
  final numbers = RegExp(
    r'\p{Nd}+(?:[.,:/-]\p{Nd}+)*',
    unicode: true,
  ).allMatches(text);
  final mixed = text.runes.any(_strongRight) && numbers.isNotEmpty;
  final spans = <_Map>[];
  if (mixed) {
    int i = 0, offset = 0;
    for (final match in numbers) {
      offset += text.substring(i, match.start).runes.length;
      final end = offset + match.group(0)!.runes.length;
      if (match.start == 0 ||
          ![0x2066, 0x2068].contains(text.codeUnitAt(match.start - 1)) ||
          match.end == text.length ||
          text.codeUnitAt(match.end) != 0x2069) {
        spans.add({'start': offset, 'end': end, 'check': 'inspect-bidi'});
      }
      i = match.end;
      offset = end;
    }
  }
  return {
    'mixed': mixed,
    'spans': spans,
    'unmirrored': [
      for (final icon in sample['icons'])
        if (icon['directional'] == true &&
            _equal.equals(icon['rtl'], icon['ltr']))
          icon['id'],
    ],
    'unexpectedOrder': !_equal.equals(
      sample['expectedOrder'],
      sample['actualOrder'],
    ),
  };
}

_Map reviewTranslations(_Map data) {
  final packages = <String, dynamic>{};
  final configs = data['packages'] as _Map;
  final templates = _locale(261, {
    'packages': {
      for (final item in configs.entries) item.key: item.value['l10n'] ?? {},
    },
  });
  for (final entry in configs.entries) {
    final config = entry.value, template = templates[entry.key];
    final _Map files = config['files'], source = files[template];
    final translations = <String, dynamic>{};
    for (final item in files.entries) {
      if (item.key == template) continue;
      final _Map target = item.value;
      final changed = source.keys
          .where(
            (key) =>
                !key.startsWith('@') &&
                target.containsKey(key) &&
                !_equal.equals(
                  _arbArguments(source, key),
                  _arbArguments(target, key),
                ),
          )
          .sorted();
      translations[item.key] = {
        ..._missing(source, target, config['fallback'] ?? <String, dynamic>{}),
        'parameters': changed,
        'noOther': _plurals(target),
      };
    }
    packages[entry.key] = {'source': template, 'translations': translations};
  }
  final int precision = data['decimals'];
  _check(precision >= 0 && precision <= 4);
  final amount = _decimalAmount(
    data['amount'],
    data['locale'],
    precision,
    halfUp: true,
  );

  final [before, after] = data['state'] as List;
  final String instant = data['instant'];
  _zoneTime(instant, 'UTC');
  return {
    if (data.containsKey('directions'))
      'directions': [
        for (final sample in data['directions']) directionChecks(sample),
      ],
    'packages': packages,
    'times': {
      for (final zone in data['zones'])
        zone: _zoneTime(instant, zone, anyZone: true),
    },
    'rounded': amount.rounded,
    'display': amount.display,
    'preserved': _present(before) && _equal.equals(before, after),
  };
}
