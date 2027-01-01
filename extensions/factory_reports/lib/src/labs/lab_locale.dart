part of '../../lab.dart';

final _pluralHeader = RegExp(r'\{(\w+)\s*,\s*plural\s*,');
final _branchHeader = RegExp(r'(=\d+|zero|one|two|few|many|other)\s*\{');
_Map _pluralExamples(String s, String locale, List numbers) {
  _check(['de', 'en'].contains(locale.split(RegExp('[-_]')).first), 'locale');
  final header = _pluralHeader.firstMatch(s);
  _check(header != null, 'plural');
  final branches = <String, String>{};
  var i = header!.end;
  while (i < s.length) {
    while (i < s.length && s[i].trim().isEmpty) {
      i++;
    }
    if (i < s.length && s[i] == '}') break;
    final match = _branchHeader.matchAsPrefix(s, i);
    _check(match != null && !branches.containsKey(match[1]), 'branch');
    final start = i = match!.end;
    var depth = 1;
    while (i < s.length && depth > 0) {
      if (s[i] == '{') depth++;
      if (s[i] == '}') depth--;
      i++;
    }
    _check(depth == 0, 'unclosed');
    branches[match[1]!] = s.substring(start, i - 1);
  }
  _check(i < s.length && branches.containsKey('other'), 'other');
  final out = <String, dynamic>{};
  for (final number in numbers) {
    _check(number is int, 'integer');
    final text =
        branches['=$number'] ??
        (number.abs() == 1 ? branches['one'] : null) ??
        branches['other']!;
    out['$number'] =
        s.substring(0, header.start) +
        text
            .replaceAll('{${header[1]}}', '$number')
            .replaceAll('#', '$number') +
        s.substring(i + 1);
  }
  return out;
}

dynamic _plurals(_Map messages) {
  if (messages['entries'] is! _Map || !messages.containsKey('locale'))
    return _missingPlural(messages);
  final result = <String, dynamic>{};
  final locale = messages['locale'];
  for (final e in _entries(messages['entries'])) {
    if (e.key.startsWith('@') ||
        e.value is! String ||
        !_pluralKey.hasMatch(e.value))
      continue;
    try {
      result[e.key] = {
        'locale': locale,
        'examples': _pluralExamples(
          e.value,
          locale,
          messages['values'] ?? [0, 1, 2, 5, 100],
        ),
      };
    } on FormatException catch (err) {
      result[e.key] = {'locale': locale, 'error': err.message};
    }
  }
  return result;
}

final _letter = RegExp(r'^\p{L}$', unicode: true);
String _pseudo(String s) {
  final out = StringBuffer('[');
  var escaped = false, depth = 0;
  for (final rune in s.runes) {
    final c = String.fromCharCode(rune);
    if (escaped || c == '\\') {
      out.write(c);
      escaped = !escaped;
      continue;
    }
    if (c == '{') depth++;
    out.write(c);
    if (depth == 0 && _letter.hasMatch(c)) out.write(c);
    if (c == '}') depth--;
    _check(depth >= 0);
  }
  _check(depth == 0);
  return '${out.toString()}]';
}

bool _zonesReady = false;
String _zoneTime(String raw, String zone, {bool anyZone = false}) {
  _check(
    anyZone ||
        const ['Europe/Berlin', 'UTC', 'America/New_York'].contains(zone),
  );
  _check(RegExp(r'[Tt ]\d{2}.*(?:Z|[+-]\d\d(?::?\d\d)?)$').hasMatch(raw));
  final stamp = DateTime.parse(raw);
  _check(stamp.isUtc);
  final parts = RegExp(
    r'^(\d{4})-?(\d\d)-?(\d\d)[Tt ](\d\d)(?::?(\d\d))?(?::?(\d\d))?',
  ).firstMatch(raw)!;
  final y = int.parse(parts[1]!),
      m = int.parse(parts[2]!),
      d = int.parse(parts[3]!);
  _check(
    y >= 1 &&
        m >= 1 &&
        m <= 12 &&
        d >= 1 &&
        d <= DateTime.utc(y, m + 1, 0).day &&
        int.parse(parts[4]!) < 24 &&
        int.parse(parts[5] ?? '0') < 60 &&
        int.parse(parts[6] ?? '0') < 60,
  );
  if (!_zonesReady) {
    zones.initializeTimeZones();
    _zonesReady = true;
  }
  final local = tz.TZDateTime.from(stamp, tz.getLocation(zone));
  String two(int n) => n.toString().padLeft(2, '0');
  final offset = local.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final micro = local.millisecond * 1000 + local.microsecond;
  final fraction = micro == 0 ? '' : '.${micro.toString().padLeft(6, '0')}';
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)}T${two(local.hour)}:${two(local.minute)}:${two(local.second)}$fraction$sign${two(offset.inHours.abs())}:${two(offset.inMinutes.abs() % 60)}';
}

// The lab rounds ties to even. The standalone ARB checks use half-up.
String _money(dynamic amount, String locale) =>
    _decimalAmount(amount, locale, 2, halfUp: false).display;
({String rounded, String display}) _decimalAmount(
  dynamic amount,
  String locale,
  int precision, {
  required bool halfUp,
}) {
  final match = RegExp(r'^([+-]?)(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$')
      .firstMatch(amount.toString().trim());
  _check(match != null);
  final fraction = match![3] ?? '';
  final digits = match[2]! + fraction;
  final shift = int.parse(match[4] ?? '0') + precision - fraction.length;
  _check(
    digits.isNotEmpty &&
        digits.length <= 2048 &&
        shift >= -4096 &&
        shift <= 4096,
  );
  var cents = BigInt.parse(digits, radix: 10);
  final factor = BigInt.from(10).pow(shift.abs());
  if (shift < 0) {
    final rest = (cents % factor) * BigInt.two;
    cents = cents ~/ factor;
    if (rest > factor || rest == factor && (halfUp || cents.isOdd))
      cents += BigInt.one;
  } else {
    cents *= factor;
  }
  final german = locale.toLowerCase().split(RegExp('[-_]')).first == 'de';
  if (halfUp) _check(cents.toString().length <= 28);
  final text = cents.toString().padLeft(precision + 1, '0');
  final sign = match[1] == '-' ? '-' : '';
  final boundary = text.length - precision;
  final value = StringBuffer(sign);
  for (var i = 0; i < boundary; i++) {
    if (i > 0 && (boundary - i) % 3 == 0) value.write(german ? '.' : ',');
    value.write(text[i]);
  }
  if (precision > 0)
    value
      ..write(german ? ',' : '.')
      ..write(text.substring(boundary));
  final rounded =
      sign +
      text.substring(0, boundary) +
      (precision > 0 ? '.${text.substring(boundary)}' : '');
  return (rounded: rounded, display: value.toString());
}

_Map _exchange(_Map original, _Map current, _Map delivery) {
  if (delivery['translations'] is! _Map || !delivery.containsKey('baseline')) {
    final valid = {
      for (final e in delivery.entries)
        if (original.containsKey(e.key) &&
            _equal.equals(original[e.key], current[e.key]))
          e.key: e.value,
    };
    return {
      'accepted': valid,
      'hold': delivery.keys.toSet().difference(valid.keys.toSet()).sorted(),
    };
  }
  _Map entry(_Map data, String k) => {
    'text': data[k],
    'metadata': data['@$k'] ?? {},
  };
  Set<String> params(String text) => {
    for (final m in RegExp(r'\{(\w+)\s*[,}]').allMatches(text)) m[1]!,
  };
  final changed = {
    for (final k in current.keys)
      if (!k.startsWith('@') &&
          !_equal.equals(entry(current, k), entry(delivery['baseline'], k)))
        k: entry(current, k),
  };
  final accepted = <String, String>{}, hold = <String>[];
  for (final e in _entries(delivery['translations'])) {
    final k = e.key, v = e.value;
    if (!changed.containsKey(k) ||
        !original.containsKey(k) ||
        !_equal.equals(entry(original, k), entry(current, k)) ||
        v is! String ||
        v.trim().isEmpty ||
        !_equal.equals(params(v), params(current[k]))) {
      hold.add(k);
    } else {
      accepted[k] = v;
    }
  }
  return {'export': changed, 'accepted': accepted, 'hold': hold..sort()};
}

dynamic _locale(int phase, _Map a) => switch (phase) {
  261 => {
    for (final e in _entries(a['packages']))
      e.key:
          "${e.value['arb-dir'] ?? 'lib/l10n'}/${e.value['template-arb-file'] ?? 'app_en.arb'}",
  },
  262 => _missing(a['base'], a['translated'], a['fallback']),
  263 => _placeholders(a['base'], a['target']),
  264 => _plurals(a['messages']),
  265 => _literals(a['source']),
  266 => {
    for (final e in _entries(a['arb']))
      e.key: e.key.startsWith('@') ? e.value : _pseudo(e.value),
  },
  267 => [
    for (final row in a['widgets'])
      if (['left', 'right'].contains(row[1]) && !row[2]) row[0],
  ],
  268 => [_zoneTime(a['utc'], a['zone']), _money(a['amount'], a['locale'])],
  269 => _exchange(a['original'], a['current'], a['delivery']),
  270 => {
    for (final k in a['locales'])
      k: _diff(['strings', 'formats', 'layout', 'review'], a['proof'][k] ?? []),
  },
  _ => throw const FormatException(),
};
