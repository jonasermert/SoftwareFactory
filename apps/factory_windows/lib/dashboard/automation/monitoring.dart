import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../quality/checks.dart';
import '../quality/benchmark_center.dart';
import '../appearance/design.dart';
import '../quality/flutter_bench.dart';
import '../quality/factory_bench.dart';

typedef _Map = Map<String, dynamic>;
const modes = {
  'both': 'Analysis and testing',
  'analyze': 'Analysis',
  'test': 'Tests',
};
String interval(int m) => m == 1440
    ? 'Daily'
    : m < 60
    ? '$m min'
    : '${m ~/ 60} h';
String statusLabel(String status) =>
    const {
      "passed": "Passed",
      "failed": "Error",
      "cancelled": "Cancelled",
      "error": "Process errors",
      "timeout": "Time limit",
      "blocked": "Blocked",
    }[status] ??
    status;
String date(DateTime time) => time.toLocal().toString().substring(0, 16);
String name(_Map r) => r['repository'].toString().split('/').last;

class MonitoringPanel extends StatefulWidget {
  const MonitoringPanel({
    super.key,
    required this.request,
    required this.desktop,
    this.initial,
    this.pickDirectory,
  });
  final Future<String> Function(String, String) request;
  final bool desktop;
  final String? initial;
  final Future<String?> Function()? pickDirectory;
  @override
  State<MonitoringPanel> createState() => _MonitoringPanelState();
}

class _MonitoringPanelState extends State<MonitoringPanel> {
  List<_Map> rows = [];
  bool loading = true, tools = false, pending = false, paused = false;
  String? error;
  String filter = 'All';
  String query = '';
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load([_Map? action]) async {
    if (pending) return;
    timer?.cancel();
    pending = true;
    try {
      final data = jsonDecode(
        await widget.request(
          'monitor',
          jsonEncode(action ?? {'action': 'status'}),
        ),
      );
      if (!mounted) return;
      if (data['error'] != null) throw const FormatException();
      rows = (data['rows'] as List).cast<_Map>();
      tools = data['tools'] == true;
      error = data['issue'] == null
          ? null
          : 'Schedules could not be checked. Check profile folders.';
    } catch (_) {
      error = action == null
          ? 'Monitoring not achievable.'
          : 'Changes in the change. Check checkout, branch and git origin.';
    } finally {
      pending = false;
      if (mounted) {
        setState(() => loading = false);
        if (!paused)
          timer = Timer(
            Duration(seconds: rows.any((r) => r['active'] != null) ? 3 : 20),
            () => load(),
          );
      }
    }
  }

  Future<void> edit(_Map row) async {
    if (pending) return;
    paused = true;
    pending = true;
    late final String branch;
    try {
      final current = jsonDecode(
        await widget.request(
          'monitor',
          jsonEncode({'action': 'preview', 'key': row['key']}),
        ),
      );
      if (!mounted) return;
      if (current['directory'] != row['directory'])
        throw const FormatException();
      branch = current['branch'] as String;
    } catch (_) {
      if (mounted)
        setState(() => error = 'Please check and reload branch and checkout.');
      paused = false;
      return;
    } finally {
      pending = false;
    }
    if (!mounted) return;
    timer?.cancel();
    final plan = row['plan'];
    int minutes = plan?['minutes'] ?? 60;
    String mode = plan?['mode'] ?? 'both';
    bool watch = plan?['watch'] == 1;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            context.tr("Schedule · {0}", [name(row)]),
            style: geist(21, weight: 700),
          ),
          content: SizedBox(
            width: 490,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("Branch · $branch", style: geist(15, weight: 600)),
                  SelectableText(
                    row['directory'],
                    style: geist(13, mono: true),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.tr(
                      "Use only trusted projects. Code on this branch runs as the {0} even after you close this dialog.",
                      [
                        widget.desktop
                            ? context.tr("Windows user")
                            : context.tr("server user"),
                      ],
                    ),
                    style: geist(14, height: 1.45),
                  ),
                  const SizedBox(height: 18),
                  label(context.tr("Test tests")),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final option in modes.entries)
                        ChoiceChip(
                          label: Text(context.tr(option.value)),
                          selected: mode == option.key,
                          onSelected: (_) => update(() => mode = option.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  label(context.tr("Interval")),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final m in [15, 30, 60, 180, 360, 720, 1440])
                        ChoiceChip(
                          label: Text(context.tr(interval(m))),
                          selected: minutes == m,
                          onSelected: (_) => update(() => minutes = m),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr("Check for new local commit")),
                    subtitle: Text(
                      context.tr(
                        "Checks the head all 30 Seconds. No automatic pull.",
                      ),
                    ),
                    value: watch,
                    onChanged: (v) => update(() => watch = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr("Cancel")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.tr("Activate schedule")),
            ),
          ],
        ),
      ),
    );
    paused = false;
    if (mounted)
      await load(
        yes == true
            ? {
                'action': 'enable',
                "branch": branch,
                'key': row['key'],
                'minutes': minutes,
                'mode': mode,
                'watch': watch,
                'directory': row['directory'],
              }
            : null,
      );
  }

  Future<void> checks(_Map row) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ChecksDialog(
        project: row['key'],
        name: name(row),
        request: widget.request,
        webHost: !widget.desktop,
        directory: tools ? row['directory'] : null,
      ),
    );
    if (mounted) await load();
  }

  Widget card(_Map row) {
    final bench = row['benchmark'];
    final plan = row['plan'], last = row['last'], deps = row['dependencies'];
    final packages = (deps?['packages'] as List? ?? []).cast<_Map>();
    final running = row['active'];
    final enabled = tools && row['directory'] != null;
    final bad = plan?['issue'] != null;
    return Container(
      padding: const EdgeInsets.all(18),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(name(row), style: geist(19, weight: 700)),
              Text(
                plan == null
                    ? context.tr("Manual")
                    : !tools
                    ? context.tr("Paused")
                    : bad
                    ? context.tr("Test blocked")
                    : '${context.tr((modes[plan["mode"]]).toString())} · ${context.tr((interval(plan["minutes"])).toString())}',
                style: geist(
                  14,
                  weight: 600,
                  color: bad
                      ? context.colors.red
                      : plan != null && tools
                      ? context.colors.green
                      : context.colors.muted,
                ),
              ),
              if (running != null)
                Text(
                  context.tr("Running · {0}", [running]),
                  style: geist(14, weight: 600),
                ),
            ],
          ),
          if (bench != null)
            Text(
              'Benchmark · ${bench["count"]} × flutter ${bench["mode"]} · ${interval(bench["minutes"])}'
              '${bench["issue"] == null ? "" : context.tr(" · Interrupted")}',
              style: geist(
                14,
                color: bench['issue'] == null
                    ? context.colors.green
                    : context.colors.red,
              ),
            ),
          if (plan != null) ...[
            const SizedBox(height: 8),
            Text(
              '${plan["branch"]} · ${plan["watch"] == 1 ? context.tr("On a new commit and on schedule") : context.tr("On schedule")}',
              style: geist(13, mono: true),
            ),
            if (bad)
              Text(
                plan['issue'] == 'sdk'
                    ? context.tr("Checking Flutters in the PATH.")
                    : context.tr(
                        "Check Branch, Git origin and project folder.",
                      ),
                style: geist(13, color: context.colors.red),
              )
            else if (tools)
              Text(
                context.tr("Next date · {0}", [
                  date(DateTime.fromMillisecondsSinceEpoch(plan["due"] * 1000)),
                ]),
                style: geist(13, color: context.colors.muted),
              ),
          ],
          const SizedBox(height: 10),
          Text(
            context.tr("{0} passed · {1} failed · {2} cancelled · {3} s", [
              row["passed"],
              row["failed"],
              row["cancelled"],
              row["seconds"].toString(),
            ]),
            style: geist(14),
          ),
          if (last != null)
            Text(
              '${date(DateTime.parse(last["started"]))} · flutter ${last["mode"]} · ${context.tr((statusLabel(last["status"])).toString())} · ${last["commit"].toString().split("").take(8).join()}',
              style: geist(
                13,
                color: ['error', 'failed', 'timeout'].contains(last['status'])
                    ? context.colors.red
                    : context.colors.muted,
                mono: true,
              ),
            ),
          if (deps == null)
            Text(
              context.tr("Packages not yet checked"),
              style: geist(13, color: context.colors.muted),
            )
          else if (deps['status'] != 'passed')
            Text(
              context.tr("Packet query not completed · {0}", [
                context.tr(statusLabel(deps["status"])),
              ]),
              style: geist(13, color: context.colors.red),
            )
          else if (packages.isEmpty)
            Text(
              context.tr("Packages currently · {0}", [
                date(DateTime.parse(deps["started"])),
              ]),
              style: geist(13, color: context.colors.green),
            )
          else
            Material(
              type: MaterialType.transparency,
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  '${packages.length == 1 ? context.tr("Update for 1 package") : context.tr("Updates for {0} Packages", [packages.length])} · ${date(DateTime.parse(deps["started"]))}',
                  style: geist(14, weight: 600),
                ),
                children: [
                  for (final p in packages)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SelectableText(
                        context.tr("{0} · {1} → {2} · Resolvable: {3} · {4}", [
                          p["name"],
                          p["current"],
                          p["latest"],
                          p["resolvable"] ?? "–",
                          p["direct"] ? "direct" : "indirect",
                        ]),
                        style: geist(13, mono: true, height: 1.6),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (enabled)
                FilledButton.icon(
                  onPressed: () => edit(row),
                  icon: const Icon(Icons.schedule, size: 18),
                  label: Text(
                    plan == null
                        ? context.tr("Setting up timetable")
                        : context.tr("Changes to schedule"),
                  ),
                ),
              if (enabled || bench != null || row['benchmarkHistory'] == true)
                OutlinedButton.icon(
                  icon: const Icon(Icons.insights, size: 18),
                  label: Text(context.tr("Benchmark-Center")),
                  onPressed: () async {
                    await showDialog<void>(
                      context: context,
                      builder: (_) => BenchmarkCenter(
                        project: row,
                        request: widget.request,
                        enabled: enabled,
                        desktop: widget.desktop,
                      ),
                    );
                    if (mounted) await load();
                  },
                ),
              if (enabled || (row["history"] == true && widget.desktop))
                OutlinedButton(
                  onPressed: () => checks(row),
                  child: Text(
                    enabled
                        ? context.tr("Examinations & Packages")
                        : context.tr("History"),
                  ),
                ),
              if (plan != null)
                TextButton(
                  onPressed: () =>
                      load({'action': 'disable', 'key': row['key']}),
                  child: Text(context.tr("Deactivate schedule")),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    int sum(String key) => rows.fold<int>(0, (n, r) => n + (r[key] as int));
    final passed = sum('passed'), failed = sum('failed');
    final rate = passed + failed == 0
        ? '–'
        : '${(passed * 100 / (passed + failed)).toStringAsFixed(1)} %';
    final visible = rows
        .where(
          (r) =>
              name(r).toLowerCase().contains(query) &&
              switch (filter) {
                'Planned' => r['plan'] != null || r['benchmark'] != null,
                'Error' =>
                  r['failed'] > 0 ||
                      r['plan']?['issue'] != null ||
                      r['benchmark']?['issue'] != null,
                'Package updates' =>
                  (r['dependencies']?['packages'] as List? ?? []).isNotEmpty,
                _ => true,
              },
        )
        .toList();
    visible.sort(
      (a, b) => a["key"] == b["key"]
          ? 0
          : a['key'] == widget.initial
          ? -1
          : b['key'] == widget.initial
          ? 1
          : name(a).compareTo(name(b)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label(
          widget.desktop
              ? context.tr("Local monitoring / Windows")
              : context.tr("Monitoring / Dashboard machine"),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 24,
          runSpacing: 10,
          children: [
            for (final v in [
              (rate, context.tr("Success rate")),
              ('$passed', context.tr("Passed")),
              ('$failed', 'Error'),
              (
                '${rows.where((r) => r["plan"] != null).length + rows.where((r) => r["benchmark"] != null).length}',
                context.tr("Timetables"),
              ),
            ])
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr(v.$1), style: geist(25, weight: 700)),
                  Text(v.$2, style: geist(13, color: context.colors.muted)),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          context.tr(
            "Up to 50 checks per project. Cancelled runs do not affect the pass rate. Schedules run while {0} is active.",
            [
              widget.desktop
                  ? context.tr("the desktop app")
                  : context.tr("the web server"),
            ],
          ),
          style: geist(13, color: context.colors.muted, height: 1.4),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 215,
              child: TextField(
                decoration: InputDecoration(
                  hintText: context.tr("Find project"),
                  isDense: true,
                ),
                onChanged: (v) =>
                    setState(() => query = v.trim().toLowerCase()),
              ),
            ),
            for (final option in ['All', 'Planned', 'Error', 'Package updates'])
              ChoiceChip(
                label: Text(context.tr(option)),
                selected: option == filter,
                onSelected: (_) => setState(() => filter = option),
              ),
            OutlinedButton.icon(
              label: const Text('Factory Bench'),
              icon: const Icon(Icons.speed),
              onPressed: !tools || !rows.any((r) => r['directory'] != null)
                  ? null
                  : () async {
                      await showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => FactoryBench(
                          projects: rows
                              .where((r) => r['directory'] != null)
                              .toList(),
                          initial: widget.initial,
                          request: widget.request,
                          pickDirectory: widget.pickDirectory,
                        ),
                      );
                      if (mounted) await load();
                    },
            ),
            OutlinedButton.icon(
              label: const Text('Flutter Bench'),
              icon: const Icon(Icons.leaderboard_outlined),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const FlutterBench(),
              ),
            ),
            IconButton(
              tooltip: context.tr("Reload"),
              icon: const Icon(Icons.refresh),
              onPressed: () => load(),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (loading) const LinearProgressIndicator(color: gold),
        if (error != null)
          liveMessage(
            context.tr(error!),
            style: geist(14, color: context.colors.red),
          ),
        if (!tools && !loading)
          Text(
            context.tr(
              "Tool execution is disabled. Check FACTORY_WEB_TOOLS and the allowed checkouts.",
            ),
          ),
        if (!loading && visible.isEmpty)
          Text(
            rows.isEmpty
                ? context.tr("Assign a trusted checkout first.")
                : context.tr("No suitable projects."),
          ),
        for (final row in visible) card(row),
      ],
    );
  }
}
