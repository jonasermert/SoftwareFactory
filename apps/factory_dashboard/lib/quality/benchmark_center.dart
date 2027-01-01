import 'package:jaspr/dom.dart' show circle, line, svg;

import '../ui/ui.dart';

import 'dart:convert';
import 'dart:math' as math;

import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;
const _periods = {
  60: 'Hourly',
  360: 'All 6 Hours',
  720: 'All 12 Hours',
  1440: 'Daily',
  10080: 'Weekly',
};
String _date(DateTime d) => d.toLocal().toString().substring(0, 16);
String _percent(num v) => '${v.toStringAsFixed(1)} %';
double _rate(_Map r) => 100 * r['passed'] / r['count'];

class BenchmarkCenter extends StatefulComponent {
  const BenchmarkCenter({
    super.key,
    required this.project,
    required this.request,
    required this.enabled,
  });
  final _Map project;
  final bool enabled;
  final Future<String> Function(String, String) request;
  @override
  State<BenchmarkCenter> createState() => _BenchmarkCenterState();
}

class _BenchmarkCenterState extends State<BenchmarkCenter> {
  _Map? plan;
  List<_Map> history = [];
  bool busy = false, loaded = false;
  String mode = 'test';
  int count = 3, minutes = 1440, days = 30;
  String? branch, notice, selectedBranch;
  final minimum = TextEditingController(text: '90');
  final maximum = TextEditingController(text: '0');
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    minimum.dispose();
    maximum.dispose();
    super.dispose();
  }

  Future<_Map> call(String action, [_Map? args]) async {
    final data = jsonDecode(
      await component.request(
        'monitor',
        jsonEncode({
          'action': action,
          'key': component.project['key'],
          ...?args,
        }),
      ),
    ) as _Map;
    if (data['error'] != null)
      throw data['error'] == 'dirty'
          ? 'Please save changes first and choose a clean git stand.'
          : 'Check and reload branch and project folders.';
    return data;
  }

  Future<void> load([String action = 'benchStatus']) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final low = int.tryParse(minimum.text), high = int.tryParse(maximum.text);
      if (action == 'benchEnable' &&
          (low == null ||
              low < 1 ||
              low > 100 ||
              high == null ||
              high < 0 ||
              high > 1800)) {
        throw 'Success rate of 1 until 100 and duration of 0 until 1800 Enter the seconds.';
      }
      final data = await call(
        action,
        action == 'benchEnable'
            ? {
                'directory': component.project['directory'],
                'branch': branch,
                'mode': mode,
                'count': count,
                'minutes': minutes,
                'minimum': low,
                'maximum': high,
              }
            : null,
      );
      if (!mounted) return;
      plan = data['plan'];
      history = (data['history'] as List).cast<_Map>();
      loaded = true;
      final source = plan ?? history.firstOrNull;
      if (source != null) {
        mode = source['mode'];
        count = source['count'];
        minutes = plan?['minutes'] ?? 1440;
        minimum.text = source['minimum'].toString();
        maximum.text = source['maximum'].toString();
      }
      branch = null;
      if (action != 'benchStatus')
        notice = plan == null ? 'Schedule deactivated.' : 'Time stored.';
      if (component.enabled) {
        final current = await call('preview');
        if (current['directory'] != component.project['directory'])
          throw 'Project folder has changed. Reloading of the Overload.';
        branch = current['branch'];
      }
    } catch (e) {
      notice = e is String ? e : 'Request failed. Please reload.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirm() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr("Activate automatic checks?")),
        content: Text(
          context.tr(
            "{0}\nBranch · {1}\n{2} · {3} × flutter {4}\n\nOnly for trustworthy projects. New commits on this branch will also be executed. An existing benchmark schedule is replaced.",
            [
              component.project["directory"],
              branch,
              context.tr((_periods[minutes]).toString()),
              count,
              mode,
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr("Cancel")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr("Activation")),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await load('benchEnable');
  }

  Component choices<T>(
    Map<T, String> values,
    T current,
    ValueChanged<T> change,
  ) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final e in values.entries)
        ChoiceChip(
          label: Text(context.tr(e.value)),
          selected: current == e.key,
          onSelected: busy ? null : (_) => setState(() => change(e.key)),
        ),
    ],
  );

  @override
  Component build(BuildContext context) {
    final matching = history
        .where((r) => r['mode'] == mode && r['count'] == count)
        .toList();
    final branches = {for (final r in matching) r["branch"] as String};
    final activeBranch = branches.contains(selectedBranch)
        ? selectedBranch
        : branches.contains(plan?["branch"])
        ? plan!["branch"] as String
        : branches.firstOrNull ?? branch;
    final cutoff = DateTime.now().toUtc().subtract(Duration(days: days));
    final visible = matching
        .where(
          (r) =>
              r['branch'] == activeBranch &&
              DateTime.parse(r['started']).isAfter(cutoff),
        )
        .toList();
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 6, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr("Benchmark-Center"),
                      style: geist(21, weight: 700),
                    ),
                  ),
                  IconButton(
                    onPressed: busy ? null : () => load(),
                    tooltip: context.tr("Reload"),
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: context.tr("Close"),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (busy) const LinearProgressIndicator(color: gold),
            Flexible(
              child: ScrollArea(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      component.project['repository'],
                      style: geist(16, weight: 600),
                    ),
                    if (notice != null)
                      Text(context.tr(notice!), style: geist(14, weight: 600)),
                    if (loaded) ...[
                      if (plan != null) ...[
                        Text(
                          context.tr("Active · {0} · {1} × flutter {2} · {3}", [
                            plan!["branch"],
                            plan!["count"],
                            plan!["mode"],
                            context.tr((_periods[plan!["minutes"]]).toString()),
                          ]),
                        ),
                        Text(
                          context.tr("Next date · {0}", [
                            _date(
                              DateTime.fromMillisecondsSinceEpoch(
                                plan!["due"] * 1000,
                              ),
                            ),
                          ]),
                        ),
                        if (plan!['issue'] != null)
                          Text(
                            context.tr("Final series interrupted · {0}", [
                              plan!["issue"],
                            ]),
                            style: geist(14, color: context.colors.red),
                          ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: busy ? null : () => load('benchDisable'),
                            child: Text(context.tr("Disable benchmark")),
                          ),
                        ),
                      ] else
                        Text(context.tr("No automatic benchmark set up.")),
                      const SizedBox(height: 12),
                      label(context.tr("Scenario and series length")),
                      choices(
                        {'test': 'flutter test', 'analyze': 'flutter analyze'},
                        mode,
                        (v) => mode = v,
                      ),
                      choices(
                        {3: '3 ×', 5: '5 ×', 10: '10 ×'},
                        count,
                        (v) => count = v,
                      ),
                      if (branch != null) ...[
                        const SizedBox(height: 12),
                        label(context.tr("Schedule · {0}", [branch])),
                        choices(_periods, minutes, (v) => minutes = v),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final input in [
                              (minimum, context.tr("Minimum quota (%)")),
                              (maximum, context.tr("Max. Ø-Duration (s))")),
                            ])
                              SizedBox(
                                width: 200,
                                child: TextField(
                                  controller: input.$1,
                                  enabled: !busy,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: input.$2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            "Set the time limit to 0 to disable it. Series run while {0} is active. Notifications flag threshold violations and falling pass rates.",
                            [context.tr("the web server")],
                          ),
                          style: geist(13, color: context.colors.muted),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.icon(
                            onPressed: busy ? null : confirm,
                            icon: const Icon(Icons.schedule),
                            label: Text(
                              plan == null
                                  ? context.tr("Schedule benchmark")
                                  : context.tr("Save time schedule"),
                            ),
                          ),
                        ),
                      ],
                      const Divider(height: 28),
                      if (branches.length > 1)
                        DropdownButton<String>(
                          isExpanded: true,
                          value: activeBranch,
                          items: [
                            for (final b in branches)
                              DropdownMenuItem(
                                value: b,
                                child: Text(b, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (v) => setState(() => selectedBranch = v),
                        ),
                      label(
                        'Trend · ${activeBranch ?? context.tr("Project")} · $count × flutter $mode',
                      ),
                      choices(
                        {
                          7: context.tr("7 Days"),
                          30: context.tr("30 Days"),
                          90: context.tr("90 Days"),
                          365: context.tr("1 Year"),
                        },
                        days,
                        (v) => days = v,
                      ),
                      const SizedBox(height: 10),
                      if (visible.isEmpty)
                        Text(
                          context.tr(
                            "No complete planned series in this selection.",
                          ),
                        )
                      else ...[
                        Text(
                          context.tr("{0} Series · last {1} passed · Ø {2} s", [
                            visible.length,
                            _percent(_rate(visible.first)),
                            visible.first["seconds"].toStringAsFixed(2),
                          ]),
                          style: geist(15, weight: 600),
                        ),
                        _Trend(data: visible, days: days),
                        const SizedBox(height: 12),
                        label(context.tr("Latest series")),
                        for (final r in visible.take(10))
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_date(DateTime.parse(r["started"]))} · ${r["head"].toString().substring(0, 8)} · ${r["passed"]}/$count · Ø ${r["seconds"].toStringAsFixed(2)} s',
                                  style: geist(13, mono: true),
                                ),
                                if (r['warning'] != '')
                                  Text(
                                    r['warning'],
                                    style: geist(
                                      13,
                                      color: context.colors.red,
                                      weight: 600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Trend extends StatelessComponent {
  const _Trend({required this.data, required this.days});
  final List<_Map> data;
  final int days;
  @override
  Component build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final groups = <int, List<_Map>>{};
    for (final r in data) {
      final age = now
          .difference(DateTime.parse(r['started']))
          .inDays
          .clamp(0, days - 1);
      (groups[days - 1 - age] ??= []).add(r);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final quality in [true, false])
          Builder(
            builder: (context) {
              final values = <int, double>{
                for (final e in groups.entries)
                  e.key:
                      e.value.fold<double>(
                        0,
                        (n, r) => n + (quality ? _rate(r) : r['seconds']),
                      ) /
                      e.value.length,
              };
              final ceiling = quality
                  ? 100.0
                  : math.max(
                      1.0,
                      values.values.reduce(math.max).ceilToDouble(),
                    );
              return Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      quality
                          ? context.tr("Success rate · 0–100 %")
                          : context.tr("Medium maturity · 0–{0} s", [
                              ceiling.toInt(),
                            ]),
                      style: geist(13, weight: 600),
                    ),
                    _Chart(
                      values,
                      days,
                      ceiling,
                      quality ? context.colors.green : context.colors.ink,
                    ),
                  ],
                ),
              );
            },
          ),
        Text(
          context.tr(
            "Before {0} Days → now · Mean values per 24 Hours. Gaps mark periods without measurement.",
            [days],
          ),
          style: geist(12, color: context.colors.muted),
        ),
      ],
    );
  }
}

/// One point for each day with a measurement. Gaps stay empty.
class _Chart extends StatelessComponent {
  const _Chart(this.values, this.days, this.ceiling, this.color);
  final Map<int, double> values;
  final int days;
  final double ceiling;
  final Color color;

  @override
  Component build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      const height = 78.0;
      final width = space.maxWidth;
      final step = (width - 10) / (days - 1);
      String at(double value) => value.toStringAsFixed(2);
      (double, double) point(int day) =>
          (5 + day * step, height - 6 - (height - 12) * values[day]! / ceiling);
      final measured = [
        for (var day = 0; day < days; day++)
          if (values[day] != null) day,
      ];
      return svg(
        classes: 'chart',
        viewBox: '0 0 ${at(width)} $height',
        attributes: const {'aria-hidden': 'true'},
        styles: inline({'color': color.css}),
        [
          for (final y in [6.0, height / 2, height - 6])
            line(
              x1: '5',
              x2: at(width - 5),
              y1: '$y',
              y2: '$y',
              classes: 'grid',
              const [],
            ),
          for (final day in measured)
            if (values[day - 1] != null)
              line(
                x1: at(point(day - 1).$1),
                y1: at(point(day - 1).$2),
                x2: at(point(day).$1),
                y2: at(point(day).$2),
                const [],
              ),
          for (final day in measured)
            circle(
              cx: at(point(day).$1),
              cy: at(point(day).$2),
              r: days <= 30 ? '3.5' : '1.8',
              const [],
            ),
        ],
      );
    },
  );
}
