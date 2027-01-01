part of '../../lab.dart';

Map<String, String> _resolveTokens(_Map colors) {
  final resolved = <String, String>{};
  for (final e in colors.entries) {
    _check(RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(e.key));
    String value = e.value;
    final seen = <String>{};
    while (value.startsWith(r'$')) {
      _check(seen.add(value));
      value = colors[value.substring(1)];
    }
    _check(RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value));
    resolved[e.key] = value;
  }
  return resolved;
}

List hardcodedColors(_Map files, List exceptions) {
  final color = RegExp(r'Color\(\s*0x\w{8}');
  return [
    for (final e in files.entries)
      if (!exceptions.contains(e.key))
        for (final (i, line) in _lines(e.value).indexed)
          if (color.hasMatch(line)) [e.key, i + 1],
  ];
}

List _impact(List changed, _Map uses) {
  final dirty = changed.toSet();
  while (true) {
    final more = uses.entries
        .where(
          (e) =>
              !dirty.contains(e.key) && (e.value as List).any(dirty.contains),
        )
        .map((e) => e.key)
        .toList();
    if (more.isEmpty) return _diff(dirty.toList(), changed);
    dirty.addAll(more);
  }
}

dynamic _design(int phase, _Map a) {
  switch (phase) {
    case 241:
      final List spacing = a['spacing'];
      _check(
        spacing.isNotEmpty &&
            spacing.first >= 0 &&
            _equal.equals(_ordered(spacing), spacing),
      );
      return {'colors': _resolveTokens(a['colors']), 'spacing': spacing};
    case 242:
      final accent = _resolveTokens(a['colors'])['accent']!.substring(1);
      return 'ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Color(0xff$accent)), useMaterial3: true)';
    case 243:
      final lines = _resolveTokens(a['colors']).entries
          .map((e) => "  --color-${e.key.replaceAll('_', '-')}: ${e.value};");
      return '@theme {\n${lines.join('\n')}\n}';
    case 244:
      return hardcodedColors(a['files'], a['exceptPaths']);
    case 245:
      final groups = <String, List>{};
      for (final w in a['widgets']) {
        (groups['${w[0]}/${w[1]}'] ??= []).add(w[2]);
      }
      return groups.map((k, v) => MapEntry(k, _ordered(v)));
    case 246:
      return {
        for (final e in _entries(a['components']))
          e.key: _diff(['empty', 'loading', 'loaded', 'error'], e.value),
      };
    case 247:
      final num width = a['columnWidth'],
          scale = a['scale'],
          space = a['spacing'];
      final widths = (a['widths'] as List).cast<num>();
      _check(
        width > 0 && scale > 0 && space >= 0 && widths.every((w) => w > 0),
      );
      return [
        for (final w in widths) max(1, (w + space) ~/ (width * scale + space)),
      ];
    case 248:
      final List standard = a['standard'], reduced = a['reduced'];
      return {
        'same': _equal.equals(standard.last, reduced.last),
        'stepsSaved': standard.length - reduced.length,
      };
    case 249:
      return _impact(a['changed'], a['uses']);
    case 250:
      final byApp = <String, dynamic>{};
      for (final e in _entries(a['apps'])) {
        final config = e.value;
        if (config is List) {
          final matches = _intersection(a['changed'], config);
          if (matches.isNotEmpty) byApp[e.key] = matches;
        } else {
          final widgets = _impact(a['changed'], config['uses']),
              local = _intersection(a['changed'], config['overrides'] ?? []);
          if (widgets.isNotEmpty || local.isNotEmpty)
            byApp[e.key] = {
              'widgets': widgets,
              'reviewOverrides': local,
              'migration': local.isEmpty
                  ? 'Updating Tokens'
                  : 'Reconcile local values',
              'visualReview': 'open',
            };
        }
      }
      return byApp;
    default:
      throw const FormatException();
  }
}
