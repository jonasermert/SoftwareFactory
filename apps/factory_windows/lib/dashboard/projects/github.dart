import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import 'project_picker.dart';
import '../platform/native_hooks.dart';

typedef _Json = Map<String, dynamic>;
const _groups = {
  'pulls': 'Pull Requests',
  'issues': 'Issues',
  'commits': 'Commits',
};
const _reviews = {
  'APPROVED': 'Approved',
  'REVIEW_REQUIRED': 'Review open',
  'CHANGES_REQUESTED': 'Changes requested',
};
const _states = {'OPEN': 'Open', 'CLOSED': 'Closed', 'MERGED': 'Integrated'};

class GithubPanel extends StatefulWidget {
  const GithubPanel({
    this.desktop = false,
    this.canImport = false,
    this.openTask,
    this.openLink = openGithub,
    super.key,
    required this.projects,
    required this.initial,
    required this.request,
  });
  final List<_Json> projects;
  final bool desktop, canImport;
  final void Function(String) openLink;
  final Future<void> Function(String, int)? openTask;
  final String? initial;
  final Future<String> Function(String, String) request;
  @override
  State<GithubPanel> createState() => _GithubPanelState();
}

class _GithubPanelState extends State<GithubPanel> {
  String? get initialProject =>
      widget.projects.any((p) => p['key'] == widget.initial)
      ? widget.initial
      : widget.projects.firstOrNull?['key'];
  late String? keyName = initialProject;
  DialogRoute<bool>? preview;
  String group = 'pulls', search = '';
  bool loading = false, openOnly = false;
  _Json? data;
  int epoch = 0;
  bool saving = false;
  String? issueError;

  Future<void> openIssue(_Json item) async {
    if (saving || loading || data == null || widget.openTask == null) return;
    final key = keyName!;
    final id = epoch;
    final view = data!;
    final repo = view['canonical'] ?? view['repository'];
    final url = 'https://github.com/$repo/issues/${item["number"]}';
    int? task = item['taskId'];
    if (task == null) {
      if (!widget.canImport || view['status'] != 'ok') return;
      final route = DialogRoute<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.tr("Taking Issue as a Task?")),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextButton(
                  onPressed: () => widget.openLink(url),
                  child: Text('$repo #${item["number"]} ↗'),
                ),
                Text(item['title'], style: geist(17, weight: 650)),
                Text(context.tr("Local map · GitHub remains unchanged.")),
                if ((item['title'] as String).runes.length > 140)
                  Text(
                    context.tr(
                      "The card title is placed on 140 Signs shortened.",
                    ),
                  ),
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
              child: Text(context.tr("Create task")),
            ),
          ],
        ),
      );
      preview = route;
      final confirmed = await Navigator.of(
        context,
        rootNavigator: true,
      ).push(route);
      if (preview == route) preview = null;
      if (!mounted || confirmed != true || id != epoch || !widget.canImport)
        return;
    }
    setState(() {
      saving = true;
      issueError = null;
    });
    try {
      if (task == null) {
        final result = jsonDecode(
          await widget.request(
            'github',
            jsonEncode({
              'action': 'importIssue',
              'project': key,
              'confirm': true,
              'repositoryId': view['repositoryId'],
              'number': item['number'],
              'title': item['title'],
            }),
          ),
        ) as _Json;
        if (result['error'] != null) throw const FormatException();
        task = result['taskId'] as int;
        if (task <= 0) throw const FormatException();
        if (!mounted || id != epoch) return;
        // A navigation failure must not offer a second import.
        item['taskId'] = task;
      }
      if (mounted && id == epoch) await widget.openTask!(key, task);
    } catch (_) {
      if (mounted && id == epoch)
        setState(() => issueError = 'Card unavailable. Refresh GitHub.');
    } finally {
      if (mounted && id == epoch) setState(() => saving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    fetch();
  }

  @override
  void didUpdateWidget(GithubPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _Json? selected(GithubPanel panel) =>
        panel.projects.where((p) => p['key'] == keyName).firstOrNull;
    final current = selected(widget);
    final switched = widget.initial != oldWidget.initial;
    if (switched ||
        current == null ||
        current['repository'] != selected(oldWidget)?['repository'] ||
        widget.canImport != oldWidget.canImport) {
      changeProject(switched || current == null ? initialProject : keyName);
    }
  }

  void changeProject(String? next) {
    // Invalidate pending reads, imports and confirmations, even if access
    // returns before the old response arrives.
    epoch++;
    final oldPreview = preview;
    preview = null;
    if (oldPreview != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (oldPreview.isActive) oldPreview.navigator?.removeRoute(oldPreview);
      });
    }
    keyName = next;
    data = null;
    issueError = null;
    saving = false;
    loading = false;
    search = '';
    fetch();
  }

  Future<void> fetch() async {
    final key = keyName;
    if (key == null) return;
    final id = ++epoch;
    setState(() {
      loading = true;
      issueError = null;
    });
    try {
      final result = jsonDecode(
        await widget.request('github', jsonEncode({'project': key})),
      ) as _Json;
      if (!mounted || id != epoch) return;
      if (result['repository'] != null &&
          !widget.projects.any(
            (p) => p['key'] == key && p['repository'] == result['repository'],
          ))
        throw const FormatException();
      data = result;
    } catch (_) {
      if (!mounted || id != epoch) return;
      data = data?['fetchedAt'] == null
          ? {'status': 'unavailable'}
          : {...data!, 'status': 'stale'};
    } finally {
      if (mounted && id == epoch) setState(() => loading = false);
    }
  }

  String timestamp(String value) {
    final time = DateTime.parse(value).toUtc().toIso8601String();
    return '${time.substring(8, 10)}.${time.substring(5, 7)}.${time.substring(0, 4)} · ${time.substring(11, 16)} UTC';
  }

  @override
  Widget build(BuildContext context) {
    final status = data?['status'];
    final rows = (data?[group] as List? ?? [])
        .cast<_Json>()
        .where(
          (r) =>
              (group == 'commits' || !openOnly || r['state'] == 'OPEN') &&
              [
                r['title'],
                if (r['number'] != null) "#${r['number']}",
                r['sha'] ?? '',
              ].join(' ').toLowerCase().contains(search),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProjectPicker(
          projects: widget.projects,
          selected: keyName,
          onChanged: (value) {
            if (keyName == value) return;
            changeProject(value);
          },
        ),
        const SizedBox(height: 18),
        if (keyName == null) Text(context.tr("No registered projects.")),
        if (loading || saving) const LinearProgressIndicator(),
        if (issueError != null)
          liveMessage(
            context.tr(issueError!),
            urgent: true,
            style: geist(14, color: context.colors.red),
          ),
        if (status == 'disabled')
          copyableText(
            widget.desktop
                ? context.tr(
                    "GitHub is deactivated. Administrators can enable sync under Projects → GitHub.",
                  )
                : context.tr(
                    "GitHub is disabled for this project. Dashboard with FACTORY_GITHUB={0} Starting.",
                    [keyName],
                  ),
          ),
        if (status == 'unavailable')
          Text(
            context.tr(
              "GitHub not available. Check registration and project access.",
            ),
          ),
        if (status == 'stale')
          Text(
            context.tr("GitHub not available. Last known state."),
            style: geist(15, color: context.colors.red, weight: 600),
          ),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (data?['fetchedAt'] != null) ...[
              Text(
                data!['canonical'] ?? data!['repository'],
                style: geist(18, weight: 650),
              ),
              Text(
                timestamp(data!['fetchedAt']),
                style: geist(13, color: context.colors.muted, mono: true),
              ),
            ],
            if (keyName != null)
              OutlinedButton.icon(
                onPressed: loading || saving ? null : fetch,
                icon: const Icon(Icons.refresh, size: 17),
                label: Text(context.tr("Refresh GitHub")),
              ),
          ],
        ),
        if (data?['fetchedAt'] != null) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final e in _groups.entries)
                ChoiceChip(
                  label: Text("${e.value}  ${data![e.key].length}"),
                  selected: group == e.key,
                  onSelected: (_) => setState(() => group = e.key),
                ),
              SizedBox(
                width: 210,
                child: Semantics(
                  container: true,
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: context.tr("Title, #Nr. or SHA"),
                    ),
                    onChanged: (v) =>
                        setState(() => search = v.trim().toLowerCase()),
                  ),
                ),
              ),
              if (group != 'commits')
                FilterChip(
                  label: Text(context.tr("Open only")),
                  selected: openOnly,
                  onSelected: (v) => setState(() => openOnly = v),
                ),
            ],
          ),
          const SizedBox(height: 20),
          label(
            group == 'commits'
                ? context.tr("Standard branch · {0}", [
                    data!['branch'] == '' ? '–' : data!['branch'],
                  ])
                : context.tr("Last updated"),
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty) Text(context.tr("No suitable entries.")),
          for (final r in rows)
            Semantics(
              container: true,
              explicitChildNodes: true,
              child: entry(r),
            ),
          Text(
            context.tr(
              "Maximal 20 Entries per area. The server stores the response for 60 Seconds in memory.",
            ),
            style: geist(13, color: context.colors.muted),
          ),
        ],
      ],
    );
  }

  Widget entry(_Json r) {
    final route = switch (group) {
      'pulls' => "pull/${r['number']}",
      'issues' => "issues/${r['number']}",
      _ => "commit/${r['sha']}",
    };
    final state = r['state'];
    final status = state == 'OPEN' && r['draft'] == true
        ? 'Draft'
        : _states[state];
    final review = r['review'];
    final details = Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (status != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: smallRadius,
              color: state == 'OPEN' ? gold : context.colors.mist,
            ),
            child: Text(
              context.tr(status),
              style: geist(
                13,
                weight: 600,
                color: state == 'OPEN' ? ink : context.colors.ink,
              ),
            ),
          ),
        if (review != null)
          Text(
            context.tr(_reviews[review] ?? 'No review status'),
            style: geist(
              14,
              weight: 550,
              color: switch (review) {
                'APPROVED' => context.colors.green,
                'CHANGES_REQUESTED' => context.colors.red,
                _ => context.colors.muted,
              },
            ),
          ),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "${r['number'] == null ? '' : '#${r['number']}  '}${r['title']}",
                  style: geist(17, weight: 650),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    if (r['sha'] != null)
                      Tooltip(
                        message: r['sha'],
                        child: Text(
                          r['sha'].substring(0, 8),
                          style: geist(13, mono: true),
                        ),
                      ),
                    Text(
                      timestamp(r['date']),
                      style: geist(13, color: context.colors.muted),
                    ),
                  ],
                ),
                if (group == 'issues' &&
                    widget.openTask != null &&
                    (r['taskId'] != null ||
                        widget.canImport && data?['repositoryId'] != null))
                  OutlinedButton(
                    onPressed:
                        saving ||
                            loading ||
                            (r['taskId'] == null && data?['status'] != 'ok')
                        ? null
                        : () => openIssue(r),
                    child: Text(
                      r['taskId'] == null
                          ? context.tr("Taking on a task")
                          : context.tr("Task #{0} Open", [r["taskId"]]),
                      semanticsLabel: r['taskId'] == null
                          ? '${context.tr("Taking on a task")} · #${r["number"]}'
                          : null,
                    ),
                  ),
                if (MediaQuery.sizeOf(context).width < 900) ...[
                  const SizedBox(height: 8),
                  details,
                ],
              ],
            ),
          ),
          if (MediaQuery.sizeOf(context).width >= 900)
            Flexible(
              fit: FlexFit.loose,
              child: Align(alignment: Alignment.centerRight, child: details),
            ),
          IconButton(
            tooltip: context.tr("Open on GitHub"),
            onPressed: () => widget.openLink(
              "https://github.com/${data!['canonical'] ?? data!['repository']}/$route",
            ),
            icon: const Icon(Icons.open_in_new, size: 19),
          ),
        ],
      ),
    );
  }
}
