import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../quality/checks.dart';
import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;
const _failures = {'failed', 'error', 'timeout', 'blocked'};
const _labels = {
  'passed': 'Passed',
  'repaired': 'Repaired',
  'failed': 'Error',
  'error': 'Process errors',
  'cancelled': 'Cancelled',
  'blocked': 'Blocked',
  'timeout': 'Time limit',
};
String _date(String iso) =>
    DateTime.parse(iso).toLocal().toString().substring(0, 16);

bool _outdated(_Map item, _Map? local) {
  final commit = local?['commit'];
  return (item['changes'] ?? 0) > 0 ||
      (local?['changes'] ?? 0) > 0 ||
      (commit != null &&
          (!commit.startsWith(item['commit']) || commit == '(initial)'));
}

Set<String> overviewFlags(_Map row) {
  final flags = <String>{'All'};
  final gh = row['github'];
  final local = row['local'];
  final checks = row['checks'] as _Map;
  if ((gh['pulls'] ?? 0) > 0) flags.add('Pull Requests');
  if ((gh['issues'] ?? 0) > 0) flags.add('Issues');
  if (local?['directory'] != null) flags.add('Checkouts');
  if ((local?['changes'] ?? 0) > 0) flags.add('Changes');
  if (row['active'] != null) flags.add('Running');
  if (row['available'] == false ||
      local?['error'] == true ||
      {'unavailable', 'stale'}.contains(gh['status']))
    flags.add('Check access');
  if (_failures.contains(checks['analyze']?['status']))
    flags.add('Analysis errors');
  if (_failures.contains(checks['test']?['status'])) flags.add('Test errors');
  if (flags.contains('Analysis errors') ||
      flags.contains('Test errors') ||
      _failures.contains(row['report']?['status']))
    flags.add('Error');
  if (checks.isEmpty && row['report'] == null) flags.add('Unchecked');
  if (checks.values.any((item) => _outdated(item, local)))
    flags.add('Check revision');
  if (flags.intersection({
    'Check access',
    'Error',
    'Pull Requests',
    'Issues',
    'Changes',
    'Check revision',
  }).isNotEmpty)
    flags.add('Action needed');
  if (!flags.contains('Error') &&
      !flags.contains('Check revision') &&
      [
        'analyze',
        'test',
      ].every((key) => {'passed', 'repaired'}.contains(checks[key]?['status'])))
    flags.add('Passed');
  return flags;
}

String _state(Set<String> flags) =>
    const [
      'Running',
      'Error',
      'Check access',
      'Check revision',
      'Passed',
      'Unchecked',
    ].where(flags.contains).firstOrNull ??
    'Partially tested';

class ProjectOverview extends StatefulWidget {
  const ProjectOverview({
    super.key,
    required this.request,
    required this.desktop,
    required this.admin,
    required this.projects,
    required this.navigate,
    this.connect,
  });
  final Future<String> Function(String, String) request;
  final bool desktop, admin;
  final List<_Map> projects;
  final void Function(String, int) navigate;
  final VoidCallback? connect;
  @override
  State<ProjectOverview> createState() => _ProjectOverviewState();
}

class _ProjectOverviewState extends State<ProjectOverview> {
  Timer? timer;
  List<_Map> rows = [];
  bool loading = true, tools = false, configured = false, pending = false;
  String? error;
  String filter = 'All', query = '';
  int limit = 12;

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

  Future<void> load([String action = 'refresh']) async {
    if (pending) return;
    timer?.cancel();
    pending = true;
    if (action == 'refresh')
      setState(() {
        loading = true;
        error = null;
      });
    try {
      final data = jsonDecode(
        await widget.request('overview', jsonEncode({'action': action})),
      );
      if (!mounted) return;
      rows = (data['rows'] as List).cast<_Map>();
      loading = data['running'] == true;
      tools = data['tools'] == true;
      configured = data['configured'] == true;
      error = data['failed'] == true
          ? 'Part of the project data is missing. Check profile folders.'
          : null;
      if (loading || rows.any((r) => r['active'] != null)) {
        timer = Timer(
          Duration(milliseconds: loading ? 750 : 1700),
          () => load('status'),
        );
      }
    } catch (_) {
      error = 'Failed call. The data displayed may be obsolete.';
      loading = false;
    } finally {
      pending = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> editor(_Map row, String exe) async {
    try {
      final response = jsonDecode(
        await widget.request(
          'overview',
          jsonEncode({
            'action': 'open',
            'key': row['key'],
            'editor': exe,
            'directory': row['local']['directory'],
          }),
        ),
      );
      if (response['ok'] != true) throw const FormatException();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                "The editor could not be started. Check assignment and installation.",
              ),
            ),
          ),
        );
    }
  }

  Future<void> checks(_Map row) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ChecksDialog(
        request: widget.request,
        project: row['key'],
        name: row['repository'].split('/').last,
        directory: row['local']?['directory'],
        webHost: !widget.desktop,
      ),
    );
    if (mounted) load();
  }

  Widget card(_Map row, Set<String> flags) {
    final key = row['key'];
    final local = row['local'];
    final gh = row['github'];
    final report = row['report'];
    final state = _state(flags);
    final color = state == 'Error'
        ? context.colors.red
        : state == 'Passed'
        ? context.colors.green
        : context.colors.ink;
    final enabled = widget.admin && tools && local?['directory'] != null;
    return Container(
      padding: const EdgeInsets.all(16),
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
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                row['repository'].split('/').last,
                style: geist(18, weight: 700),
              ),
              Text(
                context.tr(state),
                style: geist(14, color: color, weight: 700),
              ),
              if (row['available'] == false)
                Text(
                  context.tr("Repository not reachable"),
                  style: geist(13, color: context.colors.red),
                ),
              if (local?['branch'] != null)
                Text(
                  '${local["branch"]} · ${local["changes"]} ${local["changes"] == 1 ? "change" : "changes"}',
                  style: geist(13, mono: true),
                ),
              if (local?['error'] == true)
                Text(
                  context.tr("Check checkout"),
                  style: geist(13, color: context.colors.red),
                ),
              if (row['active'] != null)
                Text(
                  context.tr("flutter {0} running", [row["active"]]),
                  style: geist(13, mono: true),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final entry in const {
                'analyze': 'Analysis',
                'test': 'Tests',
              }.entries)
                checkLabel(entry.value, row['checks'][entry.key], local),
              if (report != null)
                Text(
                  context.tr("Report · {0} · {1}", [
                    _labels[report["status"]] ?? report["status"],
                    report["recordedAt"],
                  ]),
                  style: geist(13, color: context.colors.muted),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              if (gh['pulls'] != null) ...[
                Text(
                  '${gh["pulls"]} ${gh["pulls"] == 1 ? context.tr("open PR") : context.tr("open PRs")}',
                  style: geist(14, weight: 600),
                ),
                Text(
                  '${gh["issues"]} ${gh["issues"] == 1 ? context.tr("open issue") : context.tr("open issues")}',
                  style: geist(14, weight: 600),
                ),
                Text(
                  '${gh["status"] == "stale" ? context.tr("Last known state") : "GitHub"} · ${_date(gh["fetchedAt"])}',
                  style: geist(
                    13,
                    color: gh['status'] == 'stale'
                        ? context.colors.red
                        : context.colors.muted,
                  ),
                ),
              ] else
                Text(switch (gh['status']) {
                  'disabled' => context.tr("GitHub not released"),
                  'pending' => context.tr("GitHub is retrieved …"),
                  _ => context.tr("GitHub not available"),
                }, style: geist(13, color: context.colors.muted)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (enabled || widget.admin && tools && local?['error'] == true)
                FilledButton.icon(
                  icon: const Icon(Icons.terminal, size: 17),
                  onPressed: () => checks(row),
                  label: Text(context.tr("Flutter tests")),
                ),
              if (enabled)
                for (final e in const {
                  'IntelliJ IDEA': 'idea64.exe',
                  'Cursor': 'Cursor.exe',
                }.entries)
                  OutlinedButton(
                    onPressed: () => editor(row, e.value),
                    child: Text(context.tr(e.key)),
                  ),
              if (gh['status'] != 'disabled')
                TextButton(
                  onPressed: () => widget.navigate(key, 5),
                  child: Text(context.tr("Opening GitHub")),
                ),
              TextButton(
                onPressed: () => widget.navigate(key, 2),
                child: Text(context.tr("Tasks")),
              ),
              if (report != null)
                TextButton(
                  onPressed: () => widget.navigate(key, 4),
                  child: Text(context.tr("Runs")),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget checkLabel(String name, _Map? item, _Map? local) {
    if (item == null)
      return Text(
        context.tr("{0} · open", [name]),
        style: geist(13, color: context.colors.muted),
      );
    final status = item['status'];
    return Text(
      '$name · ${context.tr(_labels[status] ?? status)} · ${_date(item["started"])}${_outdated(item, local) ? context.tr(" (check revision)") : ""}',
      style: geist(
        13,
        color: _failures.contains(status)
            ? context.colors.red
            : context.colors.ink,
        weight: 500,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowed = {
      for (final p in widget.projects) p['key']: p['repository'],
    };
    final list = [
      for (final row in rows)
        if (allowed[row['key']] == row['repository']) (row, overviewFlags(row)),
    ];
    int rank(Set<String> f) => f.contains('Error')
        ? 0
        : f.contains('Running')
        ? 1
        : f.contains('Action needed')
        ? 2
        : 3;
    list.sort((a, b) {
      final order = rank(a.$2).compareTo(rank(b.$2));
      return order == 0
          ? a.$1['repository'].toLowerCase().compareTo(
              b.$1['repository'].toLowerCase(),
            )
          : order;
    });
    final hits = list
        .where(
          (e) =>
              e.$2.contains(filter) &&
              '${e.$1["repository"]} ${e.$1["key"]} ${e.$1["local"]?["branch"] ?? ""}'
                  .toLowerCase()
                  .contains(query),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 310,
              child: TextField(
                decoration: InputDecoration(
                  hintText: context.tr("Project or branch"),
                  isDense: true,
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (s) => setState(() {
                  query = s.trim().toLowerCase();
                  limit = 12;
                }),
              ),
            ),
            OutlinedButton.icon(
              onPressed: loading ? null : () => load(),
              icon: const Icon(Icons.refresh, size: 17),
              label: Text(context.tr("Refresh")),
            ),
            label(
              context.tr("{0} of {1} Projects", [hits.length, list.length]),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final name in [
              'All',
              'Action needed',
              'Error',
              'Analysis errors',
              'Test errors',
              'Passed',
              'Unchecked',
              'Pull Requests',
              'Issues',
              'Check access',
              if (widget.admin) ...[
                'Checkouts',
                'Changes',
                'Check revision',
                'Running',
              ],
            ])
              if (name == "All" ||
                  filter == name ||
                  list.any((e) => e.$2.contains(name)))
                ChoiceChip(
                  label: Text(
                    '${context.tr(name)} · ${list.where((e) => e.$2.contains(name)).length}',
                  ),
                  selected: filter == name,
                  onSelected: (_) => setState(() {
                    filter = name;
                    limit = 12;
                  }),
                ),
          ],
        ),
        const SizedBox(height: 14),
        if (!widget.desktop && widget.admin)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              !configured
                  ? context.tr(
                      "Connect a project folder to see its branch, changes and checks.",
                    )
                  : tools
                  ? context.tr(
                      "Dashboard machine runs checks and opens editors.",
                    )
                  : context.tr(
                      "Working copies on the dashboard computer are only readable.",
                    ),
              style: geist(13, color: context.colors.muted),
            ),
          ),
        if (widget.connect != null && !configured && !loading)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: FilledButton.icon(
                onPressed: widget.connect,
                icon: const Icon(Icons.folder_open, size: 18),
                label: Text(context.tr("Connect project")),
              ),
            ),
          ),
        if (loading) const LinearProgressIndicator(color: gold),
        if (error != null)
          liveMessage(
            context.tr(error!),
            style: geist(14, color: context.colors.red),
          ),
        if (hits.isEmpty && !loading && error == null)
          Text(context.tr("No suitable Flutter projects.")),
        for (final item in hits.take(limit)) card(item.$1, item.$2),
        if (hits.length > limit)
          OutlinedButton(
            onPressed: () => setState(() => limit += 12),
            child: Text(context.tr("Showing other projects")),
          ),
      ],
    );
  }
}
