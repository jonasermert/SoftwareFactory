import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart';

// Public baseline, https://flutter.dev/flutterbench, retrieved 2026-12-18.
// Agent and model, Pass@5, Pass^5, mean, CI margin, total tokens, USD.
typedef _Row = (String, double, double, double, double, int, double);
const _results = <_Row>[
  ('codex 0.163.0 GPT-6.2 Astra high', 64.3, 42.9, 94.4, 0.5, 43256982, 40.90),
  (
    'claude-code 2.1.306 Claude Fable 5.2 high',
    64.3,
    35.7,
    95.1,
    1.2,
    98700511,
    122.77,
  ),
  ('codex 0.163.0 GPT-6.2 Astra max', 57.1, 42.9, 94.8, 0.9, 66566940, 69.46),
  ('codex 0.165.0 GPT-6.1 Terra max', 57.1, 35.7, 94, 0.8, 250964201, 21.89),
  (
    'claude-code 2.1.322 Claude Fable 5.2 max',
    57.1,
    21.4,
    92.7,
    1.6,
    747240450,
    476.62,
  ),
  (
    'claude-code 2.1.306 Claude Opus 5.5 medium',
    57.1,
    21.4,
    93.1,
    1.6,
    66600124,
    33.13,
  ),
  (
    'claude-code 2.1.306 Claude Opus 5.5 max',
    50,
    42.9,
    94.1,
    1.6,
    465423707,
    204.91,
  ),
  (
    'antigravity-cli 1.5.17 Gemini 4 Neon high',
    50,
    42.9,
    88.4,
    4.9,
    50954827,
    29.03,
  ),
  ('codex 0.163.0 GPT-6.2 Sol high', 50, 42.9, 92, 1.3, 44201349, 10.80),
  (
    'antigravity-cli 1.5.17 Gemini 4 Neon xhigh',
    50,
    35.7,
    92.7,
    0.9,
    92682205,
    45.23,
  ),
  ('codex 0.163.0 GPT-6.2 Sol max', 50, 35.7, 92.9, 1.3, 66253501, 16.96),
  (
    'antigravity-cli 1.5.10 Gemini 4 Hydrogen xhigh',
    50,
    28.6,
    91,
    1.4,
    248457690,
    47.93,
  ),
  (
    'claude-code 2.1.306 Claude Sonnet 5.5 max',
    50,
    21.4,
    92.6,
    1.8,
    684017773,
    140.30,
  ),
  (
    'claude-code 2.1.306 Claude Sonnet 5.5 high',
    50,
    21.4,
    89.5,
    2.1,
    51252563,
    14.46,
  ),
  (
    'antigravity-cli 1.5.10 Gemini 4 Hydrogen high',
    42.9,
    28.6,
    88.1,
    5,
    132936193,
    23.61,
  ),
  (
    'antigravity-cli 1.5.17 Gemini 4 Carbon high',
    42.9,
    21.4,
    90,
    4,
    80494335,
    53.37,
  ),
  (
    'antigravity-cli 1.4.4 Gemini 4 Carbon medium',
    42.9,
    21.4,
    89.6,
    4,
    133443248,
    62.63,
  ),
  (
    'antigravity-cli 1.5.3 Gemini 4 Argon high',
    35.7,
    14.3,
    84.5,
    5,
    99518555,
    58.91,
  ),
  ('codex 0.163.0 GPT-6 Luna max', 35.7, 0, 77, 4.6, 57669189, 1.14),
  (
    'antigravity-cli 1.5.3 Gemini 4 Argon medium',
    28.6,
    7.1,
    83.8,
    5.5,
    80837829,
    46.42,
  ),
  (
    'claude-code 2.1.306 Claude Haiku 5.5 medium',
    28.6,
    7.1,
    87,
    2,
    113614252,
    7.31,
  ),
  ('codex 0.163.0 GPT-6 Luna medium', 21.4, 0, 76.7, 3.7, 22906826, 0.45),
];

enum Metric {
  capability('Pass@5'),
  consistency('Pass^5'),
  score('Result'),
  tokens('Tokens'),
  cost('Costs');

  const Metric(this.label);
  final String label;
  num rank(_Row r) => switch (this) {
    capability => -r.$2,
    consistency => -r.$3,
    score => -r.$4,
    tokens => r.$6,
    cost => r.$7,
  };
}

class FlutterBench extends StatefulWidget {
  const FlutterBench({super.key});
  @override
  State<FlutterBench> createState() => _FlutterBenchState();
}

class _FlutterBenchState extends State<FlutterBench> {
  String query = '';
  Metric metric = Metric.capability;

  @override
  Widget build(BuildContext context) {
    final rows =
        _results.where((r) => r.$1.toLowerCase().contains(query)).toList()
          ..sort((a, b) {
            final order = metric.rank(a).compareTo(metric.rank(b));
            return order == 0
                ? _results.indexOf(a).compareTo(_results.indexOf(b))
                : order;
          });
    return Dialog(
      backgroundColor: context.colors.panel,
      shape: const RoundedRectangleBorder(borderRadius: smallRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 930),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Flutter Bench', style: geist(25, weight: 700)),
                  ),
                  IconButton(
                    tooltip: context.tr("Close"),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      label(context.tr("Official results / status 18.12.2026")),
                      const SizedBox(height: 10),
                      Text(
                        context.tr(
                          "14 Tasks with five attempts each. Pass@5 counts tasks with at least one success, pass^5 Require five successes. The result weighted function with 65 % and code quality with 35 %.",
                        ),
                        style: geist(14, height: 1.45),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.tr(
                          "mean value with 95-%-Confidence interval · Tokens and US Dollars for each complete suite. The data is from the Flutter team. Your projects are not evaluated here.",
                        ),
                        style: geist(
                          13,
                          color: context.colors.muted,
                          height: 1.4,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final e in const {
                            'Live rankings': '',
                            'Methodology': '/methodology',
                          }.entries)
                            TextButton.icon(
                              onPressed: () => openGithub(
                                'https://flutter.dev/flutterbench${e.value}',
                              ),
                              icon: const Icon(Icons.open_in_new, size: 16),
                              label: Text(context.tr(e.key)),
                            ),
                        ],
                      ),
                      const Divider(),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 240,
                            child: TextField(
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: context.tr("Agent or model"),
                                prefixIcon: Icon(Icons.search, size: 18),
                              ),
                              onChanged: (v) => setState(
                                () => query = v.trim().toLowerCase(),
                              ),
                            ),
                          ),
                          for (final m in Metric.values)
                            ChoiceChip(
                              label: Text(m.label),
                              selected: metric == m,
                              onSelected: (_) => setState(() => metric = m),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      label(
                        context.tr("{0} of {1}  /  {2} {3}", [
                          rows.length,
                          _results.length,
                          metric.label,
                          metric == Metric.cost || metric == Metric.tokens
                              ? "ascending"
                              : "descending",
                        ]),
                      ),
                      const SizedBox(height: 8),
                      for (final row in rows) entry(row),
                      if (rows.isEmpty) Text(context.tr("No suitable models.")),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget entry(_Row row) {
    final words = row.$1.split(' ');
    final values = [
      '${row.$2}%',
      '${row.$3}%',
      '${row.$4}% ± ${row.$5}',
      row.$6.toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'),
        (m) => '${m[1]}.',
      ),
      '\$${row.$7.toStringAsFixed(2)}',
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colors.line)),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 230,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(words.skip(2).join(' '), style: geist(15, weight: 650)),
                Text(
                  words.take(2).join(' '),
                  style: geist(12, color: context.colors.muted, mono: true),
                ),
              ],
            ),
          ),
          for (final m in Metric.values)
            Container(
              width: m == Metric.score || m == Metric.tokens ? 128 : 82,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: metric == m
                    ? gold.withValues(alpha: .24)
                    : context.colors.paper,
                borderRadius: smallRadius,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.label, style: geist(12, color: context.colors.muted)),
                  Text(
                    values[m.index],
                    style: geist(13, mono: true, weight: 600),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
