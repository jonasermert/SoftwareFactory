part of '../../factory_server.dart';

const _helpGuides = <String, RowData>{
  "dependency": {
    "keys": ["version solving failed", "pub failed", "pubspec.yaml"],
    "platforms": ["all"],
    "sdk": "3",
    "revision": 1,
    "checked": "2026-12-20",
    "manual": "Initial installation",
    "steps": [
      "SDK requirements in pubspec.yaml Compare .fvmrc and.",
      "Check the active version and package cache in the setup check.",
      "Repeat the resolution in the affected package and document the first deviation.",
    ],
  },
  "plugin": {
    "keys": ["missingpluginexception", "platform_channel.dart"],
    "platforms": ["all"],
    "sdk": "3",
    "revision": 1,
    "checked": "2026-12-20",
    "manual": "Blocked order",
    "steps": [
      "Compare target platform and supported implementations of the plugin.",
      "Completely quit the app and rebuild it after the plugin change.",
      "Re-check the original call with the same test case.",
    ],
  },
  "gradle": {
    "keys": ["gradle", "unsupported class file", "kotlin"],
    "platforms": ["Android"],
    "sdk": "3",
    "revision": 1,
    "checked": "2026-12-20",
    "manual": "Testing machines",
    "steps": [
      "Compare Java version of the build host with the selected gradle wrapper.",
      "Finding the First Failed Task in Local Build Output.",
      "With an unchanged variant, re-check the build.",
    ],
  },
};

const _manualSteps = [
  'Initial installation',
  'Permissions',
  'Testing machines',
  'Blocked order',
  'Review',
  'Disturbance',
  'Restarting',
];
const _recalls = ['Solvent', 'cancelled', 'Continue to be open'];

String _manual(String step) {
  final start = 5 + 4 * _manualSteps.indexOf(step);
  return 'https://github.com/jonasermert/softwarefactory/blob/main/docs/handbook.md#L$start-L${start + 2}';
}

extension _Transfer on _OperationsPage {
  Future<List<RowData>> _guidance() async {
    final cards = [
      _card(
        'Flutter error aid',
        ['Use only adjusted reporting.'],
        actions: [
          if (operator)
            _choice('Look up errors', 'guide_find', '', {
              'Diagnose': 'Diagnostic code or cleaned stack line',
              'Platform': [
                'Android',
                'iOS',
                'Web',
                'Windows',
                'macOS',
                'Linux',
              ],
              'Flutter': '3.x',
            }),
        ],
      ),
    ];
    if (op == 'guide_find') {
      final query = fields['Diagnose'].trim().toLowerCase() as String;
      _allowed(query.runes.length >= 2 && query.runes.length <= 500);
      final today = DateTime.fromMillisecondsSinceEpoch(now * 1000);
      for (final entry in _helpGuides.entries) {
        final row = entry.value, platforms = row['platforms'] as List;
        if (!platforms.contains('all') &&
            !platforms.contains(fields['Platform']))
          continue;
        if (!(row['keys'] as List).cast<String>().any(
          (v) => v.contains(query) || query.contains(v),
        ))
          continue;
        final age = DateTime.utc(
          today.year,
          today.month,
          today.day,
        ).difference(DateTime.parse("${row['checked']}T00:00:00Z")).inDays;
        final stale =
            age < 0 ||
            age > 180 ||
            fields['Flutter'].split('.').first != row['sdk'];
        cards.add(
          _card(
            "${entry.key} · Version ${row['revision']}",
            [
              stale ? 'Check SDK or timeliness' : 'Steps to contain',
              for (final (i, step) in (row['steps'] as List).indexed)
                '${i + 1}. $step',
            ],
            extra: {'url': _manual(row['manual'])},
            actions: [
              _choice(
                'Recall',
                'guide_result',
                entry.key,
                {'Result': _recalls},
                {'revision': "${row['revision']}"},
              ),
            ],
          ),
        );
      }
      if (cards.length == 1)
        cards.add(
          _card('No suitable guidance', [
            'Check diagnostic code and platform.',
          ]),
        );
    }
    if (op == 'guide_result') {
      final row = _helpGuides[ref];
      _allowed(
        row != null &&
            fields['revision'] == "${row['revision']}" &&
            _recalls.contains(fields['Result']),
      );
      await keepVersion('guide_result', {
        'key': ref,
        'revision': row!['revision'],
        'result': fields['Result'],
        'time': now,
      });
    }
    final rows = await all('guide_result');
    if (operator) {
      for (final key in _helpGuides.keys.sorted()) {
        final row = _helpGuides[key]!;
        final count = rows
            .where(
              (r) =>
                  r['key'] == key &&
                  r['revision'] == row['revision'] &&
                  _recalls.skip(1).contains(r['result']),
            )
            .length;
        if (count < 2) continue;
        const questions = [
          'Which Flutter version and platform are affected?',
          'At which step does the error occur again?',
          'What was the expected result?',
        ];
        cards.add(
          _report(
            'Template for queries · $key',
            {
              'topic': key,
              'revision': row['revision'],
              'reports': count,
              'questions': questions,
              'checks': row['steps'],
            },
            ['Carry over only adjusted information.', ...questions],
          ),
        );
      }
    }
    for (final item in rows.take(5)) {
      cards.add(
        _card("Recall · ${item['key']}", [
          item['result'],
          "Version ${item['revision']}",
        ]),
      );
    }
    return cards;
  }

  Future<List<RowData>> handover() async {
    final cards = await _guidance();
    for (final step in _manualSteps) {
      cards.add(_card('Manual · $step', [], extra: {'url': _manual(step)}));
    }
    final String name = actor['name'];
    final others = (await members()).keys.where((v) => v != name).sorted();
    if (others.isEmpty)
      return cards
        ..add(_card('Second project account missing', ['Open handover']));
    final people = [...others, name];
    const results = ['done', 'blocked'];
    if (op == 'log') {
      final minutes = int.tryParse(fields['Minutes'] ?? '', radix: 10) ?? 0;
      _allowed(
        others.contains(fields['transfer by']) &&
            _manualSteps.contains(fields['Step']) &&
            results.contains(fields['Result']) &&
            people.contains(fields['Responsible']) &&
            minutes > 0 &&
            minutes <= 1440 &&
            _filled(fields['Observation']) &&
            _filled(fields['Subsequent step']),
      );
      await keepVersion('handover', {
        'operator': name,
        'trainer': fields['transfer by'],
        'step': fields['Step'],
        'result': fields['Result'],
        'details': fields,
        'time': now,
        'edition': 1,
      });
    }
    final rows = await all('handover');
    cards.add(
      _card(
        'Manual 1 · docs/handbook.md',
        ['Log in the fresh test profile yourself.'],
        actions: [
          if (operator)
            _choice('Logging step', 'log', '', {
              'transfer by': others,
              'Step': _manualSteps,
              'Result': results,
              'Minutes': 'Time requirement',
              'Observation': 'Assistance and deviations',
              'Responsible': people,
              'Subsequent step': 'Measure or not applicable',
            }),
        ],
      ),
    );
    for (final trainer in others) {
      final subset = rows
          .where(
            (r) =>
                r['edition'] == 1 &&
                r['operator'] == name &&
                r['trainer'] == trainer,
          )
          .toList();
      final latest = <String, RowData>{};
      for (final row in subset) {
        final step = row['step'];
        if (!latest.containsKey(step) || latest[step]!['time'] < row['time'])
          latest[step] = row;
      }
      final missing = _manualSteps.where(
        (step) => latest[step]?['result'] != 'done',
      );
      cards.add(
        _report('transfer by $trainer', subset, [
          missing.isEmpty ? 'Steps logged' : "Open · ${missing.join(', ')}",
          for (final row in latest.values) _literal(row['details']),
        ]),
      );
    }
    return cards;
  }
}
