import 'dart:convert';
import 'dart:math' as math;

import 'package:factory_core/analytics_export.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart';

typedef _Map = Map<String, dynamic>;
const _units = {'day': 'Days', 'week': 'Weeks', 'month': 'Months'};
String _seconds(_Map v) =>
    v['averageSeconds'] == null ? '–' : "${v['averageSeconds']} s";
String _load(_Map v) =>
    v['utilization'] == null ? '–' : "${v['utilization']} %";
String _coverage(BuildContext context, _Map v, String field) =>
    context.tr("{0}/{1} measured", [v[field], v['runs']]);
String _money(_Map v) {
  final sums = <String>[];
  for (final code in ['EUR', 'USD']) {
    final amount = v[code];
    if (amount == null) continue;
    final places = amount % 10000 == 0 ? 2 : 6;
    sums.add(
      "${(amount / 1000000).toStringAsFixed(places).replaceAll('.', ',')} $code",
    );
  }
  return sums.isEmpty ? '–' : sums.join(' · ');
}

class AnalyticsPanel extends StatefulWidget {
  const AnalyticsPanel({
    super.key,
    required this.project,
    required this.request,
    this.save = download,
  });
  final String? project;
  final Future<String> Function(String, String) request;
  final void Function(String, String) save;
  @override
  State<AnalyticsPanel> createState() => _AnalyticsState();
}

class _AnalyticsState extends State<AnalyticsPanel> {
  String unit = 'day';
  bool workers = false;
  late Future<_Map?> response;
  Future<_Map?> fetch() async {
    final period = unit;
    final project = widget.project;
    try {
      final body = await widget.request(
        'analytics',
        jsonEncode({'unit': period, 'project': project}),
      );
      return decodeAnalyticsPayload(body, unit: period, project: project);
    } catch (_) {
      // A retry can complete before the next frame attaches FutureBuilder.
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    response = fetch();
  }

  @override
  void didUpdateWidget(AnalyticsPanel old) {
    super.didUpdateWidget(old);
    if (old.project != widget.project) response = fetch();
  }

  void reload() {
    final next = fetch();
    setState(() {
      response = next;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final e in _units.entries)
            ChoiceChip(
              label: Text(context.tr(e.value)),
              selected: unit == e.key,
              onSelected: (_) {
                unit = e.key;
                reload();
              },
            ),
          IconButton(
            tooltip: context.tr("Update analysis"),
            onPressed: reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      const SizedBox(height: 14),
      FutureBuilder<_Map?>(
        future: response,
        builder: (_, snapshot) {
          if (snapshot.connectionState != ConnectionState.done)
            return const LinearProgressIndicator();
          final payload = snapshot.data;
          if (payload == null)
            return liveMessage(
              context.tr("Analysis not available. Please retrieve."),
              style: geist(14, color: context.colors.red),
            );
          final report = payload['report'] as _Map;
          final v = report['total'] as _Map;
          final groups = report[workers ? 'workers' : 'projects'] as _Map;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    context.tr("Revision · {0} UTC", [
                      report['asOf'].substring(0, 16).replaceAll('T', ' '),
                    ]),
                    style: geist(13, color: context.colors.muted, mono: true),
                  ),
                  for (final format in ['csv', 'json'])
                    OutlinedButton.icon(
                      icon: const Icon(Icons.download, size: 16),
                      label: Text(format.toUpperCase()),
                      onPressed: () => widget.save(
                        format,
                        format == 'csv'
                            ? payload['csv']
                            : const JsonEncoder.withIndent('  ')
                                  .convert(report),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (v['runs'] == 0)
                Text(context.tr("No runs in the selected period."))
              else ...[
                LayoutBuilder(
                  builder: (_, c) {
                    final n = c.maxWidth >= 870
                        ? 4
                        : c.maxWidth >= 420
                        ? 2
                        : 1;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        for (final (name, value, note) in [
                          (
                            context.tr("Check runs"),
                            "${v['runs']}",
                            context.tr("{0} passed · {1} Error", [
                              v['passed'],
                              v['failed'],
                            ]),
                          ),
                          (
                            context.tr("Ø Duration"),
                            _seconds(v),
                            _coverage(context, v, 'timed'),
                          ),
                          (
                            context.tr("Costs covered"),
                            _money(v),
                            _coverage(context, v, 'costed'),
                          ),
                          (
                            context.tr("Loading"),
                            _load(v),
                            _coverage(context, v, 'measured'),
                          ),
                        ])
                          SizedBox(
                            width: (c.maxWidth - 12 * (n - 1)) / n,
                            child: _box(
                              context,
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  label(name),
                                  const SizedBox(height: 6),
                                  Text(
                                    value,
                                    style: geist(
                                      value.length > 14 ? 17 : 25,
                                      weight: 650,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    note,
                                    style: geist(
                                      13,
                                      color: context.colors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                _box(
                  context,
                  _Timeline(
                    key: ObjectKey(response),
                    values: report['timeline'],
                    unit: unit,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final flag in [false, true])
                      ChoiceChip(
                        label: Text(flag ? 'Worker' : 'Repositories'),
                        selected: flag == workers,
                        onSelected: (_) => setState(() => workers = flag),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final entry in groups.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _comparison(entry.key, entry.value),
                  ),
                Text(
                  context.tr(
                    "– means unknown. Costs and loading are related only to stored measurements. Exports include the entire selected period.",
                  ),
                  style: geist(13, color: context.colors.muted),
                ),
              ],
            ],
          );
        },
      ),
    ],
  );
  Widget _comparison(String name, _Map v) => _box(
    context,
    LayoutBuilder(
      builder: (_, c) => Wrap(
        spacing: 18,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: math.min(190, c.maxWidth),
            child: Text(
              name.isEmpty ? context.tr("Without allocation") : name,
              style: geist(16, weight: 650),
            ),
          ),
          Text(context.tr("{0}/{1} passed", [v['passed'], v['runs']])),
          Text("Ø ${_seconds(v)}"),
          Text("${_money(v)} · ${_coverage(context, v, 'costed')}"),
          Text(
            context.tr("Loading {0} · {1}", [
              _load(v),
              _coverage(context, v, 'measured'),
            ]),
          ),
        ],
      ),
    ),
  );
}

Widget _box(BuildContext context, Widget child) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: context.colors.panel,
    borderRadius: smallRadius,
    border: Border.all(color: context.colors.line),
  ),
  child: child,
);

class _Timeline extends StatefulWidget {
  const _Timeline({super.key, required this.values, required this.unit});
  final _Map values;
  final String unit;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  bool duration = false;
  late String selected = widget.values.keys.last;
  String short(String date) => widget.unit == 'month'
      ? date.substring(2, 7)
      : "${date.substring(8)}.${date.substring(5, 7)}";
  @override
  Widget build(BuildContext context) {
    final rows = widget.values;
    final detail = rows[selected];
    final field = duration ? 'averageSeconds' : 'runs';
    final peak = rows.values.map<num>((v) => v[field] ?? 0).reduce(math.max);
    final colors = duration
        ? {'Ø Seconds': context.colors.ink}
        : {
            'Passed': context.colors.green,
            'Error': context.colors.red,
            'Other': gold,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final flag in [false, true])
              ChoiceChip(
                label: Text(
                  flag ? context.tr("Duration") : context.tr("Results"),
                ),
                selected: duration == flag,
                onSelected: (_) => setState(() => duration = flag),
              ),
            for (final e in colors.entries)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, color: e.value, size: 10),
                  const SizedBox(width: 5),
                  Text(e.key, style: geist(13)),
                ],
              ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (_, c) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (index, date) in rows.keys.indexed)
                Expanded(
                  child: bar(
                    date,
                    rows[date],
                    peak,
                    c.maxWidth >= 700 || index == 0 || index == rows.length - 1,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.tr("{0}{1}  ·  {2} Runs  ·  Ø {3}", [
            widget.unit == 'week' ? context.tr("Week of ") : '',
            widget.unit == 'month' ? selected.substring(0, 7) : selected,
            detail['runs'],
            _seconds(detail),
          ]),
          style: geist(14, weight: 650),
        ),
        Text(
          context.tr(
            "{0} passed · {1} Error · {2} Time-outs · {3} blocked · {4} cancelled · {5} repaired",
            [
              detail['passed'],
              detail['failed'],
              detail['timeout'],
              detail['blocked'],
              detail['cancelled'],
              detail['repaired'],
            ],
          ),
          style: geist(13, color: context.colors.muted),
        ),
      ],
    );
  }

  Widget bar(String date, _Map v, num peak, bool tick) {
    final other = v['runs'] - v['passed'] - v['failed'];
    final value = duration ? v['averageSeconds'] : v['runs'];
    final active = date == selected;
    Widget part(num n, Color color) =>
        Container(height: peak == 0 ? 0 : 105 * n / peak, color: color);
    return Tooltip(
      message: context.tr("{0} · {1} Runs · Ø {2}", [
        date,
        v['runs'],
        _seconds(v),
      ]),
      child: InkWell(
        key: ValueKey(date),
        onTap: () => setState(() => selected = date),
        child: Container(
          decoration: BoxDecoration(
            color: active ? context.colors.mist : null,
            border: Border(
              bottom: BorderSide(
                color: active ? gold : context.colors.line,
                width: 3,
              ),
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 132,
                child: FractionallySizedBox(
                  widthFactor: .58,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      FittedBox(
                        child: Text(
                          value == null
                              ? '–'
                              : duration
                              ? value.toStringAsFixed(1)
                              : '$value',
                          style: geist(12, weight: 600),
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (duration)
                        part(value ?? 0, context.colors.ink)
                      else ...[
                        part(other, gold),
                        part(v['failed'], context.colors.red),
                        part(v['passed'], context.colors.green),
                      ],
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 26,
                child: Center(
                  child: FittedBox(
                    child: Text(
                      tick ? short(date) : '',
                      style: geist(12, color: context.colors.muted, mono: true),
                    ),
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
