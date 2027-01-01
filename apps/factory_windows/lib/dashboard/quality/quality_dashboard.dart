import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'checks.dart';
import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;
String _name(_Map r) => r['repository'].toString().split('/').last;
String _number(num value) => value.toStringAsFixed(1);
String _ratio(_Map? coverage) => coverage == null
    ? '–'
    : '${_number(coverage["covered"] * 100 / coverage["total"])} %';
String _stamp(_Map r) =>
    '${r["started"].toString().substring(0, 10)} · ${r["commit"]}';
int _issues(_Map r) {
  final f = r['findings'];
  return (r['debt'] as List).length +
      (r['packages']?['count'] as int? ?? 0) +
      (f == null ? 0 : (f['warning'] + f['error'] + f['info']) as int);
}

bool _attention(_Map r) =>
    _issues(r) > 0 ||
    r['checks'].values.any(
      (c) => !{'passed', 'repaired'}.contains(c['status']),
    ) ||
    (r['coverage'] != null &&
        r['coverage']['covered'] * 100 <
            r['coverage']['minimum'] * r['coverage']['total']);

class QualityDashboard extends StatefulWidget {
  const QualityDashboard({
    super.key,
    required this.request,
    required this.desktop,
    required this.navigate,
  });
  final Future<String> Function(String, String) request;
  final bool desktop;
  final void Function(String, int) navigate;
  @override
  State<QualityDashboard> createState() => _QualityDashboardState();
}

class _QualityDashboardState extends State<QualityDashboard> {
  List<_Map> rows = [];
  DateTime? today;
  String filter = 'All', query = '';
  bool busy = false, failed = false, partial = false;
  int days = 14;
  bool showAll = false;
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final data = jsonDecode(
        await widget.request('overview', '{"action":"quality"}'),
      );
      if (!mounted) return;
      today = DateTime.parse('${data["today"]}T00:00:00Z');
      partial = data['historyError'] == true;
      rows = (data['rows'] as List).cast<_Map>().toList()
        ..sort((a, b) {
          final c = ((b['score'] ?? -1) as num).compareTo(a['score'] ?? -1);
          return c == 0
              ? _name(a).toLowerCase().compareTo(_name(b).toLowerCase())
              : c;
        });
    } catch (_) {
      failed = true;
      rows = [];
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> checks(_Map row) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ChecksDialog(
        project: row['key'],
        name: _name(row),
        request: widget.request,
        webHost: !widget.desktop,
        directory: row['directory'],
      ),
    );
    if (mounted) await load();
  }

  Widget stat(String value, String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: geist(25, weight: 700, color: gold)),
      Text(title, style: geist(13, color: context.colors.paper)),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final ranked = rows.where((r) => r['score'] != null).toList();
    final measured = rows.where((r) => r['coverage'] != null).toList();
    final average = ranked.isEmpty
        ? '–'
        : _number(
            ranked.fold<double>(0, (n, r) => n + r['score']) / ranked.length,
          );
    final visible = rows
        .where(
          (r) =>
              r['repository'].toString().toLowerCase().contains(query) &&
              switch (filter) {
                'Evaluated' => r['score'] != null,
                'Measurement open' => r['score'] == null,
                'Action needed' => _attention(r),
                'Debt tickets' => (r['debt'] as List).isNotEmpty,
                _ => true,
              },
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr("Quality Dashboard"),
                style: geist(23, weight: 700),
              ),
            ),
            IconButton(
              onPressed: busy ? null : load,
              icon: const Icon(Icons.refresh),
              tooltip: context.tr("Reloading quality"),
            ),
          ],
        ),
        if (busy) const LinearProgressIndicator(color: gold),
        if (failed)
          Text(
            context.tr("Quality data not available. Please reload."),
            style: geist(14, color: context.colors.red),
          ),
        if (partial)
          Text(
            context.tr(
              "Local test history not readable. The overview is based on reports only.",
            ),
            style: geist(14, color: context.colors.red),
          ),
        if (!failed && today != null) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: context.colors.ink,
              borderRadius: smallRadius,
            ),
            child: Wrap(
              spacing: 32,
              runSpacing: 16,
              children: [
                stat(average, context.tr("Ø Health Score")),
                stat(
                  '${ranked.length} / ${rows.length}',
                  context.tr("Projects evaluated"),
                ),
                stat('${measured.length}', context.tr("With row cover")),
                stat(
                  '${rows.where(_attention).length}',
                  context.tr("Action needed"),
                ),
                stat(
                  '${rows.fold<int>(0, (n, r) => n + (r["debt"] as List).length)}',
                  context.tr("Open Debt Tickets"),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr(
              "Health score · 40 points for passing tests, 30 for clean analysis and up to 30 for line coverage. Only clean runs for the same commit in the last 30 days count. The average includes all scored projects.",
            ),
            style: geist(13, color: context.colors.muted, height: 1.45),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 210,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: context.tr("Search for a repository"),
                    isDense: true,
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                ),
              ),
              for (final f in [
                'All',
                'Evaluated',
                'Measurement open',
                'Action needed',
                'Debt tickets',
              ])
                ChoiceChip(
                  label: Text(context.tr(f)),
                  selected: filter == f,
                  onSelected: (_) => setState(() => filter = f),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (visible.isEmpty)
            Text(context.tr("No Flutter projects for this selection."))
          else ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                label(context.tr("Test tests · Heatmap")),
                for (final n in [7, 14, 30])
                  ChoiceChip(
                    label: Text(context.tr("{0} Days", [n])),
                    selected: days == n,
                    onSelected: (_) => setState(() => days = n),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final e in [
                  (context.colors.green, 'Passed'),
                  (context.colors.red, 'Error'),
                  (gold, 'Blocked / timed out'),
                  (context.colors.line, 'No measurement'),
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.square_rounded, color: e.$1, size: 15),
                      const SizedBox(width: 4),
                      Text(e.$2, style: geist(12)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            heatmap(showAll ? visible : visible.take(10).toList()),
            if (visible.length > 10)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => showAll = !showAll),
                  child: Text(
                    showAll
                        ? context.tr("Only the first 10 Displays")
                        : context.tr("All {0} Projects in the Heatmap", [
                            visible.length,
                          ]),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            label(
              context.tr("Quality ranking · {0} Projects", [visible.length]),
            ),
            const SizedBox(height: 8),
            for (final r in visible)
              card(
                r,
                r['score'] == null
                    ? null
                    : ranked.indexWhere((v) => v['score'] == r['score']) + 1,
              ),
          ],
        ],
      ],
    );
  }

  Widget heatmap(List<_Map> visible) {
    final dates = [
      for (var i = days - 1; i >= 0; i--)
        today!.subtract(Duration(days: i)).toIso8601String().substring(0, 10),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final width = math.max(24.0, (c.maxWidth - 160) / days);
        return Scrollbar(
          controller: scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 160,
                        child: Text(
                          'Tag · UTC',
                          style: geist(12, color: context.colors.muted),
                        ),
                      ),
                      for (final d in dates)
                        SizedBox(
                          width: width,
                          child: Text(
                            d.substring(8),
                            textAlign: TextAlign.center,
                            style: geist(
                              11,
                              mono: true,
                              color: context.colors.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                  for (final r in visible)
                    Row(
                      children: [
                        SizedBox(
                          width: 160,
                          child: Tooltip(
                            message: r['repository'],
                            child: Text(
                              _name(r),
                              overflow: TextOverflow.ellipsis,
                              style: geist(13, weight: 600),
                            ),
                          ),
                        ),
                        for (final d in dates) cell(r, d, width),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget cell(_Map r, String day, double width) {
    final item = r['days'][day];
    final color = item == null
        ? context.colors.line
        : item['failed'] > 0
        ? context.colors.red
        : item['other'] > 0
        ? gold
        : context.colors.green;
    final message = item == null
        ? context.tr("No measurement")
        : context.tr("{0} passed · {1} failed · {2} other", [
            item["passed"],
            item["failed"],
            item["other"],
          ]);
    return Tooltip(
      message: '${_name(r)} · $day UTC\n$message',
      child: Container(
        width: width - 4,
        height: 19,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
        child: item == null
            ? null
            : Center(
                child: Text(
                  color == context.colors.red
                      ? '×'
                      : color == context.colors.green
                      ? '✓'
                      : '!',
                  style: geist(
                    12,
                    weight: 700,
                    color: color == gold
                        ? context.colors.ink
                        : context.colors.paper,
                  ),
                ),
              ),
      ),
    );
  }

  Widget card(_Map r, int? rank) {
    final score = r['score'],
        cov = r['coverage'],
        findings = r['findings'],
        pkg = r['packages'];
    final debt = (r['debt'] as List).cast<_Map>();
    return Card(
      key: ValueKey(r['key']),
      margin: const EdgeInsets.only(bottom: 8),
      color: context.colors.panel,
      elevation: 0,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        title: Text(
          '${rank == null ? "" : "#$rank · "}${_name(r)}',
          style: geist(16, weight: 700),
        ),
        subtitle: Text(
          context.tr("{0} · Coverage {1}\n{2}", [
            score == null
                ? context.tr("Without rank")
                : "${_number(score)} / 100",
            _ratio(cov),
            score == null ? (r["reasons"] as List).join(" · ") : _stamp(cov),
          ]),
          style: geist(13, color: context.colors.muted, height: 1.45),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label(context.tr("Measurement values")),
          for (final entry in {'analyze': 'Analysis', 'test': 'Tests'}.entries)
            Builder(
              builder: (_) {
                final v = r['checks'][entry.key];
                final state =
                    const {
                      'passed': 'Passed',
                      'repaired': 'Repaired',
                      'failed': 'Error',
                      'timeout': 'Time limit',
                      'blocked': 'Blocked',
                      'error': 'Process errors',
                    }[v?['status']] ??
                    'Open';
                return Text(
                  '${entry.value} · $state${v == null ? "" : " · ${_stamp(v)}"}',
                );
              },
            ),
          if (cov != null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: cov['covered'] / cov['total'],
              minHeight: 7,
              color: cov['covered'] * 100 < cov['minimum'] * cov['total']
                  ? context.colors.red
                  : context.colors.green,
              backgroundColor: context.colors.mist,
            ),
            Text(
              context.tr("{0} of {1} Lines · {2}", [
                cov["covered"],
                cov["total"],
                _stamp(cov),
              ]),
            ),
            if (cov['minimum'] > 0)
              Text(
                context.tr("Minimum rate in the report · {0} %", [
                  cov["minimum"],
                ]),
              ),
          ] else
            Text(
              context.tr(
                "Row coverage missing. Execute test coverage or provide LCOV test report.",
              ),
            ),
          const SizedBox(height: 14),
          label(context.tr("Technical debt and maintenance")),
          Text(
            findings == null
                ? context.tr("No detailed analysis results available.")
                : context.tr("{0} Error · {1} Warnings · {2} Notes{3}", [
                    findings["error"],
                    findings["warning"],
                    findings["info"],
                    findings["truncated"]
                        ? context.tr(" · output truncated")
                        : "",
                  ]),
          ),
          Text(
            pkg == null
                ? context.tr("Package status unknown.")
                : context.tr("{0} Direct package updates · {1}", [
                    pkg["count"],
                    _stamp(pkg),
                  ]),
          ),
          if (pkg != null && pkg['count'] > 0)
            Text((pkg['names'] as List).join(', ')),
          Text(context.tr("{0} Open Debt Tickets", [debt.length])),
          for (final t in debt.take(5)) Text('#${t["id"]} · ${t["title"]}'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (r['directory'] != null)
                FilledButton(
                  onPressed: () => checks(r),
                  child: Text(context.tr("Testing and test coverage")),
                ),
              OutlinedButton(
                onPressed: () => widget.navigate(r['key'], 2),
                child: Text(context.tr("Opening up tasks")),
              ),
              OutlinedButton(
                onPressed: () => widget.navigate(r['key'], 4),
                child: Text(context.tr("Opening the runs")),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
