import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:factory_dashboard/quality/bench_series.dart';

import 'bench_save.dart';
import '../appearance/design.dart';

class FactoryBench extends StatefulWidget {
  const FactoryBench({
    super.key,
    required this.projects,
    required this.request,
    this.initial,
    this.pickDirectory,
  });
  final List<BenchRow> projects;
  final String? initial;
  final Future<String> Function(String, String) request;
  final Future<String?> Function()? pickDirectory;
  @override
  State<FactoryBench> createState() => _FactoryBenchState();
}

class _FactoryBenchState extends State<FactoryBench> {
  late final projects = {
    for (final p in widget.projects) p['key'] as String: p,
  };
  late String keyName = projects.containsKey(widget.initial)
      ? widget.initial!
      : projects.keys.first;
  String? compare, message;
  String mode = 'test';
  int count = 3, step = 0;
  bool busy = false, running = false, stop = false;
  final history = <String, List<BenchRow>>{};
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<BenchRow> request(
    String project,
    String action, [
    BenchRow? args,
  ]) async {
    final data = jsonDecode(
      await widget.request(
        'checks',
        jsonEncode({'action': action, 'key': project, ...?args}),
      ),
    ) as BenchRow;
    if (data['error'] != null)
      throw switch (data['error']) {
        'dirty' =>
          'Please save changes and choose a clean git stand with commit.',
        'busy' => 'There is already an check.',
        'changed' => 'Branch, commit or checkout has changed.',
        'sdk' => 'Flutter missing in the PATH.',
        _ => 'Test not available. Control checkout and history.',
      };
    if (data['unsaved'] != null)
      throw 'A result could not be saved. Check profile folders.';
    history[project] = (data['history'] as List).cast<BenchRow>();
    return data;
  }

  Future<void> perform(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await task();
    } catch (e) {
      message = e is String
          ? e
          : 'Request failed. Check active run under tests.';
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          running = false;
        });
    }
  }

  Future<void> refresh() => perform(() async {
    history.clear();
    await request(keyName, 'status');
    if (mounted && compare != null) await request(compare!, 'status');
  });

  Future<void> run() => perform(() async {
    running = true;
    stop = false;
    String? previous;
    for (int i = 1; i <= count && mounted && !stop; i++) {
      setState(() => step = i);
      var data = await request(keyName, 'start', {
        'mode': mode,
        'directory': projects[keyName]!['directory'],
        'bench': {'count': count, if (previous != null) 'previous': previous},
      });
      final id = data['launched'] as String;
      while (mounted && data['active']?['id'] == id) {
        if (stop) {
          await request(keyName, 'cancel', {'id': id});
          message = 'Request for a cancellation. No further repetitions.';
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (!mounted) return;
        data = await request(keyName, 'status');
      }
      if (!mounted) return;
      final row = history[keyName]!.firstWhere((r) => r['id'] == id);
      if (row['trigger'] != 'bench' ||
          !{'passed', 'failed'}.contains(row['status'])) {
        message = context.tr("Series ended · {0}", [row["status"]]);
        return;
      }
      previous = id;
    }
    message = stop ? 'Series stopped.' : 'Series completed.';
  });

  Widget selector(
    String title,
    String value,
    Map<String, String> items,
    ValueChanged<String> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      label(title),
      DropdownButton<String>(
        isExpanded: true,
        value: value,
        items: [
          for (final e in items.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: busy
            ? null
            : (v) {
                if (v != null) {
                  setState(() => change(v));
                  refresh();
                }
              },
      ),
    ],
  );

  Widget results(String project, List<BenchSeries> series) {
    final current = series.where((s) => s.complete).firstOrNull;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(projects[project]!['repository'], style: geist(17, weight: 700)),
          if (current != null) ...[
            Text(
              '${current.score!.toStringAsFixed(1)} %',
              style: geist(32, weight: 700),
            ),
            Text(
              context.tr("{0}/{1} passed · Ø {2} s", [
                current.passed,
                count,
                current.seconds.toStringAsFixed(2),
              ]),
            ),
            Text(current.title, style: geist(13, color: context.colors.muted)),
            if (current.baseline != null)
              Text(
                context.tr("{0} · {1} % on {2}", [
                  current.regression ? "Regression" : context.tr("Previous"),
                  current.baseline!.score!.toStringAsFixed(1),
                  current.baseline!.date,
                ]),
                style: geist(
                  14,
                  color: current.regression
                      ? context.colors.red
                      : context.colors.green,
                ),
              ),
          ] else
            Text(
              busy
                  ? context.tr("Wait for results …")
                  : context.tr("No complete series for this selection."),
            ),
          if (series.isNotEmpty) ...[
            const SizedBox(height: 18),
            label(context.tr("History · newest first")),
            for (final s in series)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.date} · ${s.title}',
                      style: geist(12, color: context.colors.muted),
                    ),
                    const SizedBox(height: 4),
                    if (s.complete) ...[
                      LinearProgressIndicator(
                        value: s.score! / 100,
                        color: s.regression ? context.colors.red : gold,
                        backgroundColor: context.colors.mist,
                        minHeight: 8,
                        borderRadius: smallRadius,
                      ),
                      Text(
                        context.tr("{0}/{1} passed · Ø {2} s{3}", [
                          s.passed,
                          count,
                          s.seconds.toStringAsFixed(2),
                          s.regression ? " · Regression" : "",
                        ]),
                        style: geist(13),
                      ),
                    ] else
                      Text(
                        context.tr("Incomplete · {0}/{1} recorded · {2}", [
                          s.runs.length,
                          count,
                          s.last["status"],
                        ]),
                        style: geist(13),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = {
      for (final e in projects.entries) e.key: e.value['repository'] as String,
    };
    final series = {
      for (final k in [keyName, ?compare])
        k: seriesFor(k, history[k] ?? [], mode, count),
    };
    final all = series.values.expand((s) => s).toList();
    return PopScope(
      canPop: !busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Factory Bench',
                        style: geist(23, weight: 700),
                      ),
                    ),
                    IconButton(
                      onPressed: busy ? null : refresh,
                      tooltip: context.tr("Reload"),
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      tooltip: context.tr("Close"),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final width = c.maxWidth < 610
                          ? c.maxWidth
                          : (c.maxWidth - 16) / 2;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.tr(
                              "Repeat Flutter checks in a clean checkout. Only the first project is executed. Choose only trustworthy projects.",
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 16,
                            runSpacing: 10,
                            children: [
                              SizedBox(
                                width: width,
                                child: selector(
                                  context.tr("Project"),
                                  keyName,
                                  names,
                                  (v) {
                                    keyName = v;
                                    if (compare == v) compare = null;
                                  },
                                ),
                              ),
                              SizedBox(
                                width: width,
                                child: selector(
                                  context.tr("Comparison"),
                                  compare ?? '',
                                  {
                                    '': context.tr("Without comparison"),
                                    ...(Map.of(names)..remove(keyName)),
                                  },
                                  (v) => compare = v.isEmpty ? null : v,
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final m in ['analyze', 'test'])
                                ChoiceChip(
                                  label: Text('flutter $m'),
                                  selected: mode == m,
                                  onSelected: busy
                                      ? null
                                      : (_) => setState(() {
                                          mode = m;
                                          message = null;
                                        }),
                                ),
                              for (final n in [3, 5, 10])
                                ChoiceChip(
                                  label: Text('$n ×'),
                                  selected: count == n,
                                  onSelected: busy
                                      ? null
                                      : (_) => setState(() {
                                          count = n;
                                          message = null;
                                        }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (running)
                                OutlinedButton(
                                  onPressed: stop
                                      ? null
                                      : () => setState(() => stop = true),
                                  child: Text(
                                    context.tr("Stop · {0}/{1}", [step, count]),
                                  ),
                                )
                              else
                                FilledButton(
                                  onPressed: busy ? null : run,
                                  child: Text(
                                    context.tr("Starting the series"),
                                  ),
                                ),
                              for (final format in ['json', 'csv'])
                                OutlinedButton(
                                  onPressed: busy || all.isEmpty
                                      ? null
                                      : () => perform(() async {
                                          try {
                                            message = await saveBench(
                                              format,
                                              benchExport(all, format),
                                              widget.pickDirectory,
                                            );
                                          } catch (_) {
                                            message = 'Export failed. Checking storage location.';
                                          }
                                        }),
                                  child: Text(format.toUpperCase()),
                                ),
                            ],
                          ),
                          if (busy)
                            LinearProgressIndicator(
                              value: running ? (step - 1) / count : null,
                              color: gold,
                            ),
                          if (message != null)
                            SelectableText(context.tr(message!)),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 16,
                            runSpacing: 12,
                            children: [
                              for (final e in series.entries)
                                SizedBox(
                                  width: series.length == 1
                                      ? c.maxWidth
                                      : width,
                                  child: results(e.key, e.value),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            context.tr(
                              "Quality = Percentage of passes in the last complete series. A decline from the previous full series of the same branch and folder is a regression indicator. The basis is the last 50 Examinations per project.",
                            ),
                            style: geist(13, color: context.colors.muted),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
