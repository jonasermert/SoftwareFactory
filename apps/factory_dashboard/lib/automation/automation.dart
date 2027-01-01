import '../ui/ui.dart';

import 'dart:convert';

import 'automation_access.dart';
import '../appearance/design.dart';
import '../projects/project_picker.dart';

typedef _Map = Map<String, dynamic>;
const _names = {
  'issues': 'Issue triage',
  'pulls': 'Pull request review',
  'quality': 'Flutter quality',
  'dependencies': 'Dependencies',
  'release': 'Release verification',
  'agents': 'Agent handoffs',
  'notifications': 'Local notifications',
};

class AutomationPanel extends StatefulComponent {
  const AutomationPanel({
    super.key,
    required this.request,
    required this.projects,
    this.initial,
  });
  final Future<String> Function(String, String) request;
  final List<_Map> projects;
  final String? initial;
  @override
  State<AutomationPanel> createState() => _AutomationPanelState();
}

class _AutomationPanelState extends State<AutomationPanel> {
  String? project, selected;
  _Map? data;
  bool busy = false, failed = false;
  List<_Map> get runs => (data?['runs'] as List? ?? const []).cast<_Map>();

  @override
  void initState() {
    super.initState();
    _choose();
  }

  @override
  void didUpdateComponent(AutomationPanel oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (!component.projects.any((p) => p['key'] == project)) _choose();
  }

  void _choose() {
    final keys = component.projects.map((p) => p['key'] as String);
    project = keys.contains(component.initial)
        ? component.initial
        : keys.contains('softwarefactory')
        ? 'softwarefactory'
        : keys.firstOrNull;
    data = null;
    selected = null;
    if (project != null) _load();
  }

  int generation = 0;
  Future<void> _load({String? job, String? read}) async {
    final current = ++generation;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final result = jsonDecode(
        await component.request(
          'automation',
          jsonEncode({
            'project': project,
            'action': job != null
                ? 'run'
                : read != null
                ? 'read'
                : 'list',
            if (job != null) 'job': job,
            if (read != null) 'id': read,
          }),
        ),
      ) as _Map;
      if (result['runs'] is! List || result['jobs'] is! List)
        throw const FormatException();
      if (mounted && generation == current)
        setState(() {
          data = result;
        });
    } catch (_) {
      if (mounted && generation == current)
        setState(() {
          failed = true;
          data = null;
        });
    } finally {
      if (mounted && generation == current) setState(() => busy = false);
    }
  }

  @override
  Component build(BuildContext context) {
    if (project == null) return Text(context.tr("No project available."));
    final jobs = (data?['jobs'] as List? ?? const []).whereType<String>();
    final unread = runs
        .where(
          (r) =>
              r['job'] == 'notifications' &&
              r['read'] != true &&
              r['status'] == 'review',
        )
        .length;
    final visible = runs.where((r) => selected == null || r['job'] == selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(context.tr("n8n automation"), style: geist(22, weight: 700)),
            ProjectPicker(
              projects: component.projects,
              selected: project,
              onChanged: (value) {
                if (value == null || value == project) return;
                setState(() {
                  project = value;
                  data = null;
                  selected = null;
                });
                _load();
              },
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _load(),
              icon: const Icon(Icons.refresh),
              label: Text(context.tr("Refresh")),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (busy) const LinearProgressIndicator(),
        if (failed)
          Text(
            context.tr(
              "Automation unavailable. Check your admin session and refresh.",
            ),
            style: geist(14, color: context.colors.red),
          ),
        if (data != null) ...[
          Text(
            data!['desktop'] == true
                ? context.tr("Desktop profile · local checks only")
                : data!['connected'] == true
                ? context.tr("n8n access configured for this project")
                : context.tr(
                    "Local checks only · n8n access is off for this project",
                  ),
            style: geist(14, weight: 600),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              "Inspect existing evidence and prepare handoffs. Import, agent execution and publishing still require approval.",
            ),
            style: geist(14, color: context.colors.muted),
          ),
          if (data!['access'] is Map) ...[
            const SizedBox(height: 16),
            AutomationAccess(
              key: ValueKey(project),
              request: component.request,
              project: project!,
              data: data!,
              onChanged: (value) {
                if (!busy) setState(() => data = value);
              },
            ),
          ],
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 850
                  ? 4
                  : box.maxWidth >= 470
                  ? 2
                  : 1;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final job in jobs)
                    SizedBox(
                      width: (box.maxWidth - 10 * (columns - 1)) / columns,
                      child: OutlinedButton(
                        onPressed: busy ? null : () => _load(job: job),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            context.tr(_names[job] ?? job),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              label(context.tr("Recent results")),
              ChoiceChip(
                label: Text(context.tr("All")),
                selected: selected == null,
                onSelected: (_) => setState(() => selected = null),
              ),
              ChoiceChip(
                label: Text(context.tr("Inbox · {0} unread", [unread])),
                selected: selected == 'notifications',
                onSelected: (_) => setState(() => selected = 'notifications'),
              ),
            ],
          ),
          if (visible.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text(
                context.tr("No results yet. Choose a workflow above."),
              ),
            ),
          for (final run in visible) _entry(run),
        ],
      ],
    );
  }

  Component _entry(_Map run) {
    final status = run['status'];
    final color = switch (status) {
      'ok' => context.colors.green,
      'error' => context.colors.red,
      'review' => const Color(0xff815309),
      _ => context.colors.muted,
    };
    final date = DateTime.parse(run['time'])
        .toLocal()
        .toString()
        .substring(0, 16);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                status.toString().toUpperCase(),
                style: geist(12, weight: 700, color: color, mono: true),
              ),
              Text(
                context.tr(_names[run['job']] ?? run['job']),
                style: geist(16, weight: 700),
              ),
              Text(
                '${run["source"]} · $date',
                style: geist(12, color: context.colors.muted, mono: true),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(run['message'], style: geist(14)),
          for (final item in run['items'])
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                item,
                style: geist(13, color: context.colors.muted, mono: true),
              ),
            ),
          if (run['count'] > run['items'].length)
            Text(context.tr("Showing 20 of {0}", [run["count"]])),
          if (run['job'] == 'notifications' &&
              run['read'] != true &&
              status == 'review')
            TextButton(
              onPressed: busy ? null : () => _load(read: run['id']),
              child: Text(context.tr("Mark as read")),
            ),
        ],
      ),
    );
  }
}
