import '../appearance/appearance.dart';

import 'dart:async';

import 'package:factory_core/public_status.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, KeyDownEvent, KeyRepeatEvent;

import '../appearance/design.dart';
import '../platform/native_hooks.dart' show bindHistoryNavigation;

bool isStatusEntry(Uri url) =>
    url.path == '/status' || (url.path == '/' && url.fragment == '/status');

const _names = {
  'api': 'Factory API',
  'board': 'Task database',
  'catalog': 'Project catalogue',
  'reports': 'Reporting folders',
  'flutter': 'Flutter SDK',
  'scheduler': 'Time control',
};
const _descriptions = {
  'api': 'Local Engine Response',
  'board': 'Read access to the task board',
  'catalog': 'Loaded project registration',
  'reports': 'Readability of the report folder',
  'flutter': 'Flutter in the search path of the executing computer',
  'scheduler': 'Ongoing worker without reported memory error',
};
// Only the four public workflow stages are UI copy. Keep other values and
// the operator's published message verbatim.
String _stage(BuildContext context, Object? stage) => switch (stage) {
  'Investigation' || 'Untersuchung' => context.tr('Investigation'),
  'Cause recognised' || 'Ursache erkannt' => context.tr('Cause recognised'),
  'Observation' || 'Beobachtung' => context.tr('Observation'),
  'Fixed' || 'Behoben' => context.tr('Fixed'),
  String value => value,
  _ => context.tr('Unknown'),
};

String _date(int seconds) => DateTime.fromMillisecondsSinceEpoch(
  seconds * 1000,
  isUtc: true,
).toString().substring(0, 16);
String _percent(int n, int total) =>
    total == 0 ? 'No data' : '${(100 * n / total).toStringAsFixed(2)} %';

class StatusLink extends StatelessWidget {
  const StatusLink({super.key});
  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => Navigator.pushNamed(context, '/status'),
    icon: const Icon(Icons.monitor_heart_outlined, size: 18),
    label: Text(context.tr("System status")),
  );
}

class ServiceStatusPage extends StatefulWidget {
  const ServiceStatusPage({super.key, required this.request});
  final Future<String> Function(String, String) request;
  @override
  State<ServiceStatusPage> createState() => _ServiceStatusPageState();
}

class _ServiceStatusPageState extends State<ServiceStatusPage> {
  Map? data;
  bool busy = false, offline = false;
  int period = 90;
  String componentFilter = '';
  bool onlyOpen = false;
  final Map<String, String> picked = {};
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

  Future<void> load() async {
    if (busy) return;
    timer?.cancel();
    setState(() => busy = true);
    try {
      data = decodePublicStatus(
        await widget.request('status', '').timeout(const Duration(seconds: 15)),
      );
      offline = false;
    } catch (_) {
      offline = true;
    } finally {
      if (mounted) {
        setState(() => busy = false);
        timer = Timer(const Duration(minutes: 1), load);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final parts = data?['components'] as Map? ?? {};
    final today =
        DateTime.tryParse(data?['at'] ?? '')?.toUtc() ?? DateTime.now().toUtc();
    final dates = [
      for (int d = period - 1; d >= 0; d--)
        today.subtract(Duration(days: d)).toIso8601String().substring(0, 10),
    ];
    final first =
        DateTime.utc(
          today.year,
          today.month,
          today.day,
        ).subtract(Duration(days: period - 1)).millisecondsSinceEpoch ~/
        1000;
    final incidents = (data?['incidents'] as List? ?? []).where(
      (item) =>
          (componentFilter.isEmpty || item['component'] == componentFilter) &&
          (item['end'] == null || (!onlyOpen && item['end'] >= first)),
    );
    // Green works, yellow is a partial failure, red is a complete one. Without
    // a measurement the banner stays neutral.
    final failed = parts.containsValue(false);
    final works = parts.containsValue(true);
    final outage = offline || failed && !works;
    final problem = outage || failed;
    final (color, foreground) = outage
        ? (red, panel)
        : failed
        ? (gold, ink)
        : works
        ? (green, panel)
        : (context.colors.line, context.colors.ink);
    return Scaffold(
      backgroundColor: context.colors.paper,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 42),
              children: [
                const Align(
                  alignment: Alignment.centerRight,
                  child: AppearanceControls(),
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: context.tr("To the Factory"),
                      onPressed: () {
                        if (Navigator.canPop(context)) {
                          Navigator.pop(context);
                        } else {
                          Navigator.pushReplacementNamed(context, '/');
                        }
                      },
                      icon: const Icon(Icons.arrow_back),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Software Factory',
                        style: geist(19, mono: true, weight: 700),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr("Refresh status"),
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Semantics(
                  container: true,
                  header: true,
                  headingLevel: 1,
                  child: Text(
                    context.tr("System status"),
                    style: geist(34, weight: 700, spacing: -1),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  key: const Key('status-banner'),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: smallRadius,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        problem
                            ? Icons.warning_amber
                            : works
                            ? Icons.check_circle_outline
                            : Icons.info_outline,
                        color: foreground,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: liveMessage(
                          offline
                              ? context.tr("Status not achievable")
                              : data == null
                              ? context.tr("Status is loaded …")
                              : outage
                              ? context.tr("All tested systems have failed")
                              : problem
                              ? context.tr("Limitations recognised")
                              : !works
                              ? context.tr("No active measurements")
                              : context.tr("All tested systems work"),
                          style: geist(18, weight: 600, color: foreground),
                        ),
                      ),
                    ],
                  ),
                ),
                if (busy) const LinearProgressIndicator(color: gold),
                const SizedBox(height: 12),
                if (data != null) ...[
                  Text(
                    context.tr("{0} · {1} UTC · Updated every minute", [
                      offline
                          ? context.tr("Last known state")
                          : context.tr("Revision"),
                      today.toString().substring(0, 16),
                    ]),
                    style: geist(13, color: context.colors.muted),
                  ),
                  if (data!['stored'] != true)
                    Text(
                      context.tr("History not currently available."),
                      style: geist(14, color: context.colors.red),
                    ),
                  const SizedBox(height: 28),
                  Semantics(
                    container: true,
                    header: true,
                    headingLevel: 2,
                    child: label(
                      context.tr("Components · last {0} days", [period]),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final days in [7, 30, 90])
                        ChoiceChip(
                          label: Text(context.tr("{0} Days", [days])),
                          selected: period == days,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => period = days),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final key in _names.keys)
                    component(key, parts[key], dates),
                  const SizedBox(height: 10),
                  Text(
                    context.tr(
                      "Percentages show the percentage of successful samples. Green means that every sample succeeded, yellow that some failed and red that all failed. Gray means no measurement. In the event of a complete failure of the factory, no data is recorded. The most recent measurement is on the right.",
                    ),
                    style: geist(13, color: context.colors.muted, height: 1.5),
                  ),
                  const SizedBox(height: 30),
                  Semantics(
                    container: true,
                    header: true,
                    headingLevel: 2,
                    child: Text(
                      context.tr("Defect course"),
                      style: geist(23, weight: 700),
                    ),
                  ),
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        label: context.tr("Component"),
                        child: LayoutBuilder(
                          builder: (context, bounds) => DropdownButton<String>(
                            key: const Key('incident-component'),
                            isExpanded:
                                bounds.maxWidth <
                                MediaQuery.textScalerOf(context).scale(320),
                            value: componentFilter,
                            items: [
                              DropdownMenuItem(
                                value: '',
                                child: Text(context.tr("All components")),
                              ),
                              for (final item in _names.entries)
                                DropdownMenuItem(
                                  value: item.key,
                                  child: Text(context.tr(item.value)),
                                ),
                            ],
                            onChanged: (selection) => setState(
                              () => componentFilter = selection ?? '',
                            ),
                          ),
                        ),
                      ),
                      FilterChip(
                        label: Text(context.tr("Open only")),
                        selected: onlyOpen,
                        onSelected: (value) => setState(() => onlyOpen = value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final item in data?['bulletins'] ?? const [])
                    ListTile(
                      title: Text(
                        '${context.tr(_names[item["component"]] ?? 'Unknown')} · ${_stage(context, item['stage'])}',
                      ),
                      subtitle: Text(item['published']),
                    ),
                  if (incidents.isEmpty)
                    Text(
                      data!['stored'] == true
                          ? context.tr("No disturbances in the covered period.")
                          : context.tr("History not readable."),
                    ),
                  for (final i in incidents)
                    ListTile(
                      key: ValueKey('incident-${i["component"]}-${i["start"]}'),
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        i['end'] == null
                            ? Icons.error_outline
                            : Icons.check_circle_outline,
                        color: i['end'] == null
                            ? context.colors.red
                            : context.colors.green,
                      ),
                      title: Text(
                        '${context.tr(_names[i["component"]] ?? 'Unknown')} · ${i["end"] == null ? context.tr("Open") : context.tr("Resolved")}',
                      ),
                      subtitle: Text(
                        '${_date(i["start"])}${i["end"] == null ? "" : " – ${_date(i["end"])}"} UTC',
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget component(String key, bool? state, List<String> dates) {
    final counts = data?['history']?[key] as Map? ?? {};
    int ok = 0, total = 0;
    for (final day in dates) {
      final pair = counts[day];
      if (pair == null) continue;
      ok += pair[0] as int;
      total += pair[1] as int;
    }
    final color = state == null
        ? context.colors.muted
        : state
        ? context.colors.green
        : context.colors.red;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Semantics(
                container: true,
                header: true,
                headingLevel: 3,
                child: Text(
                  context.tr(_names[key]!),
                  style: geist(16, weight: 700),
                ),
              ),
              Text(
                state == null
                    ? context.tr("Not measured")
                    : state
                    ? context.tr("Operational")
                    : context.tr("Outage"),
                style: geist(13, color: color, weight: 600),
              ),
            ],
          ),
          Text(
            context.tr(_descriptions[key]!),
            style: geist(12, color: context.colors.muted),
          ),
          const SizedBox(height: 12),
          _HistoryStrip(
            key: ValueKey('$key-strip'),
            component: key,
            dates: dates,
            counts: counts,
            selection: picked[key],
            choose: (day) => setState(() => picked[key] = day),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            children: [
              Text(dates.first, style: geist(11, color: context.colors.muted)),
              Text(
                context.tr(_percent(ok, total)),
                style: geist(12, weight: 600),
              ),
              Text(
                context.tr("Today"),
                style: geist(11, color: context.colors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryStrip extends StatefulWidget {
  const _HistoryStrip({
    super.key,
    required this.component,
    required this.dates,
    required this.counts,
    required this.selection,
    required this.choose,
  });
  final String component;
  final List<String> dates;
  final Map counts;
  final String? selection;
  final ValueChanged<String> choose;

  @override
  State<_HistoryStrip> createState() => _HistoryStripState();
}

class _HistoryStripState extends State<_HistoryStrip> {
  final strip = FocusNode();
  void Function()? unbindNavigation;

  void focusChanged(bool focused) {
    unbindNavigation?.call();
    unbindNavigation = focused ? bindHistoryNavigation() : null;
    setState(() {});
  }

  @override
  void dispose() {
    unbindNavigation?.call();
    strip.dispose();
    super.dispose();
  }

  String describe(String date) {
    final pair = widget.counts[date];
    return pair == null
        ? context.tr("No measurement")
        : context.tr("{0}/{1} successful", [pair[0], pair[1]]);
  }

  Color color(String date) {
    final pair = widget.counts[date];
    if (pair == null) return context.colors.line;
    if (pair[0] == pair[1]) return context.colors.green;
    return pair[0] == 0 ? context.colors.red : gold;
  }

  @override
  Widget build(BuildContext context) {
    final dates = widget.dates;
    final id = widget.component;
    final selected = dates.contains(widget.selection)
        ? widget.selection!
        : dates.last;
    final index = dates.indexOf(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: context.tr("{0} · Daily Values", [
            context.tr((_names[id]).toString()),
          ]),
          container: true,
          explicitChildNodes: true,
          child: Focus(
            key: ValueKey('$id-focus'),
            focusNode: strip,
            onFocusChange: focusChanged,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent && event is! KeyRepeatEvent)
                return KeyEventResult.ignored;
              final target = switch (event.logicalKey) {
                LogicalKeyboardKey.arrowLeft => index - 1,
                LogicalKeyboardKey.arrowRight => index + 1,
                LogicalKeyboardKey.home => 0,
                LogicalKeyboardKey.end => dates.length - 1,
                _ => null,
              };
              if (target == null) return KeyEventResult.ignored;
              widget.choose(dates[target.clamp(0, dates.length - 1)]);
              return KeyEventResult.handled;
            },
            child: SizedBox(
              height: 36,
              child: Row(
                children: [
                  for (final day in dates)
                    Expanded(
                      child: Semantics(
                        label: '$day · ${describe(day)}',
                        selected: day == selected,
                        focused: strip.hasFocus && day == selected,
                        button: true,
                        child: Tooltip(
                          message: '$day · ${describe(day)}',
                          excludeFromSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            key: ValueKey('$id-$day'),
                            onTap: () {
                              strip.requestFocus();
                              widget.choose(day);
                            },
                            child: Container(
                              margin: const EdgeInsets.only(right: 1),
                              decoration: BoxDecoration(
                                color: color(day),
                                border:
                                    day == selected &&
                                        (strip.hasFocus ||
                                            widget.selection != null)
                                    ? Border(
                                        bottom: BorderSide(
                                          width: 4,
                                          color: context.colors.ink,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            Semantics(
              container: true,
              label: context.tr("{0} · Date", [
                context.tr((_names[id]).toString()),
              ]),
              child: DropdownButton<String>(
                key: ValueKey('$id-date'),
                value: selected,
                isDense: true,
                style: geist(12, color: context.colors.ink),
                items: [
                  for (final day in dates.reversed)
                    DropdownMenuItem(value: day, child: Text(day)),
                ],
                onChanged: (value) {
                  if (value != null) widget.choose(value);
                },
              ),
            ),
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                describe(selected),
                style: geist(12, color: context.colors.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
