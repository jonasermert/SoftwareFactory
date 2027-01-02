import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';

typedef Report = Map<String, dynamic>;
const statuses = {
  'passed': 'Passed',
  'failed': 'Error',
  'blocked': 'Blocked',
  'cancelled': 'Cancelled',
  'timeout': 'Time limit',
  'repaired': 'Corrected',
  'skipped': 'Skipped',
};
const advice = {
  'coverage': 'Coverage below the minimum. Check missing test cases.',
  'test': 'Repeat the first failed test individually.',
  'analysis': 'Checking the first analyzer finding in the terminal.',
  'format': 'Repeat format checking in the affected checkout.',
  'dependencies': 'Check SDK version and dependencies.',
  'build': 'Reproducting the first build error on the target platform.',
  'blocked': 'Check environment, git target and available tools.',
  'timeout': 'Compare the longest test step and time limit.',
  'cancelled': 'Check the work status before restart.',
  'repaired': 'Check local changes and re-test the new commit.',
};

String decimal(num value) => value.toStringAsFixed(1);
String timeLabel(num value) =>
    value < 0.1 && value > 0 ? '< 0.1 s' : '${decimal(value)} s';

class RunHistory extends StatefulWidget {
  final List<Report> rows;
  const RunHistory({super.key, required this.rows});
  @override
  State<RunHistory> createState() => _RunHistoryState();
}

class _RunHistoryState extends State<RunHistory> {
  final search = TextEditingController();
  String status = 'all';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final list = widget.rows;
    final visible = <int>[
      for (final (i, row) in list.indexed)
        if ((status == 'all' || row['status'] == status) &&
            [
              row['project'],
              row['head'],
            ].any((value) => value.toString().toLowerCase().contains(query)))
          i,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: context.tr("Project or Commit"),
            border: const OutlineInputBorder(borderRadius: smallRadius),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: context.tr("Delete the search"),
                    onPressed: () => setState(search.clear),
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final e in {'all': 'All results', ...statuses}.entries)
              if (e.key != 'skipped' &&
                  (e.key == 'all' ||
                      status == e.key ||
                      list.any((r) => r['status'] == e.key)))
                ChoiceChip(
                  label: Text(context.tr(e.value)),
                  selected: status == e.key,
                  onSelected: (_) => setState(() => status = e.key),
                ),
          ],
        ),
        const SizedBox(height: 20),
        Semantics(
          container: true,
          liveRegion: true,
          child: label(
            context.tr("{0} of {1} Runs", [visible.length, list.length]),
          ),
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty) ...[
          Text(context.tr("No suitable runs.")),
          if (status != 'all' || query.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                search.clear();
                status = 'all';
              }),
              child: Text(context.tr("Reset search filters")),
            ),
        ],
        for (final i in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              container: true,
              child: RunCard(
                row: list[i],
                previous: list
                    .skip(i + 1)
                    .where((r) => r['project'] == list[i]['project'])
                    .firstOrNull,
              ),
            ),
          ),
      ],
    );
  }
}

class RunCard extends StatelessWidget {
  final Report row;
  final Report? previous;
  const RunCard({super.key, required this.row, this.previous});
  @override
  Widget build(BuildContext context) {
    final status = row['status'] as String;
    final passed = status == 'passed';
    final color = passed ? context.colors.green : context.colors.red;
    final coverage = row['coverage'] as Report?;
    final before = previous?['coverage'] as Report?;
    final seconds = row['seconds'] as num?;
    final steps = (row['steps'] as List).cast<Report>();
    final tip = advice[row['diagnosis']] ?? advice[status];
    final percent = coverage?['percent'];
    final previousPercent = before?['percent'];
    final total = coverage?['total'], covered = coverage?['covered'];
    final minimum = coverage?['minimum'];
    final hasCounts =
        total is int &&
        total > 0 &&
        covered is int &&
        covered >= 0 &&
        covered <= total;
    final delta = percent is! num || previousPercent is! num
        ? null
        : percent - previousPercent;
    return Material(
      color: context.colors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: smallRadius,
        side: BorderSide(color: context.colors.line),
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  passed ? Icons.check_circle_outline : Icons.error_outline,
                  size: 20,
                  color: color,
                ),
                Text(row['project'], style: geist(17, weight: 700)),
                Text(
                  context.tr(statuses[status] ?? status),
                  style: geist(14, color: color, weight: 600),
                ),
                if (seconds != null)
                  Text(
                    timeLabel(seconds),
                    style: geist(13, color: context.colors.muted, mono: true),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              [
                row["recordedAt"],
                row["head"],
              ].whereType<String>().join('  ·  '),
              style: geist(12, mono: true, color: context.colors.muted),
            ),
            if (percent is num &&
                percent.isFinite &&
                percent >= 0 &&
                percent <= 100) ...[
              const SizedBox(height: 14),
              Text(
                hasCounts
                    ? context.tr("Coverage {0} % · {1}/{2} Lines", [
                        decimal(percent),
                        covered,
                        total,
                      ])
                    : context.tr("Coverage {0} %", [decimal(percent)]),
                style: geist(14, weight: 600),
              ),
              const SizedBox(height: 7),
              LinearProgressIndicator(
                minHeight: 6,
                value: hasCounts ? covered / total : percent / 100,
                backgroundColor: context.colors.mist,
                color: minimum is! num
                    ? context.colors.muted
                    : (hasCounts
                          ? covered * 100 >= minimum * total
                          : percent >= minimum)
                    ? context.colors.green
                    : context.colors.red,
              ),
              const SizedBox(height: 6),
              if (minimum is num && minimum > 0)
                Text(
                  context.tr("Minimum value {0} %", [minimum]),
                  style: geist(13, color: context.colors.muted),
                ),
              if (delta != null)
                Text(
                  context.tr(
                    "{0}{1} percentage points since the previous run ({2})",
                    [delta > 0 ? "+" : "", decimal(delta), previous!["head"]],
                  ),
                  style: geist(13, color: context.colors.muted),
                ),
            ],
            if (tip != null && !passed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(context.tr(tip), style: geist(14, height: 1.45)),
              ),
            if (steps.isNotEmpty)
              ExpansionTile(
                key: ValueKey(
                  [row['project'], row['head'], row['recordedAt']].join('/'),
                ),
                tilePadding: EdgeInsets.zero,
                title: Text(context.tr("Test steps")),
                children: [
                  for (final s in steps)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            Text(s['name'], style: geist(13, mono: true)),
                            Text(
                              context.tr(statuses[s['status']] ?? s['status']),
                            ),
                            if (s['exitCode'] != null)
                              Text(context.tr("Exit {0}", [s["exitCode"]])),
                            if (s['seconds'] != null)
                              Text(timeLabel(s['seconds'])),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
