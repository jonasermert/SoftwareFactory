import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../quality/history.dart' show statuses;

class Notice {
  final String project;
  final String title;
  final String detail;
  final bool run;
  final bool problem;
  final bool monitor;
  final bool security;
  bool read = false;
  Notice(
    this.project,
    this.title,
    this.detail, {
    this.run = false,
    this.monitor = false,
    this.security = false,
    this.problem = false,
  });
}

class ActivityFeed extends ChangeNotifier {
  final items = <Notice>[];
  int get unread => items.where((n) => !n.read).length;

  void read([Notice? target]) {
    for (final n in items) {
      if (target == null || target == n) n.read = true;
    }
    notifyListeners();
  }

  String identity(Map r) =>
      r['runId'] ?? [r['head'], r['recordedAt'], r['project']].join('/');
  void compare(Map? before, Map next) {
    if (next["securityAlerts"] == null) items.removeWhere((n) => n.security);
    before ??= {...next, "securityAlerts": []};
    final oldRuns = {for (final r in before['runs']) identity(r): r['status']};
    final oldTasks = {for (final t in before['tasks']) t['id']: t};
    final fresh = <Notice>[];
    final seen = {for (final a in before["securityAlerts"] ?? []) a["id"]};
    for (final a in next["securityAlerts"] ?? []) {
      if (!seen.contains(a["id"])) {
        fresh.add(
          Notice(
            a["key"],
            "Security · ${a["package"]}",
            "${a["key"]} · ${a["severity"]} · ${a["advisory"]}",
            security: true,
            problem: true,
          ),
        );
      }
    }
    final known = {for (final r in before["monitorAlerts"] ?? []) r["id"]};
    for (final r in next["monitorAlerts"] ?? []) {
      if (known.contains(r["id"])) continue;
      final mode = switch (r["mode"]) {
        "outdated" => "pub outdated",
        "coverage" => "test --coverage",
        _ => r["mode"],
      };
      fresh.add(
        Notice(
          r["key"],
          r['warning'] == null
              ? "flutter $mode failed"
              : 'Benchmark · ${r["warning"]}',
          r['warning'] == null
              ? "${r['key']} · ${r['started']}"
              : '${r["key"]} · $mode · ${r["passed"]}/${r["count"]} · Ø ${r["seconds"].toStringAsFixed(2)} s',
          monitor: true,
          problem: true,
        ),
      );
    }
    for (final r in next['runs']) {
      final status = r['status'];
      if (oldRuns[identity(r)] == status) continue;
      fresh.add(
        Notice(
          r['project'],
          'Check run · ${statuses[status] ?? status}',
          '${r["recordedAt"]} · ${r["head"]}',
          run: true,
          problem: status != 'passed',
        ),
      );
    }
    const labels = {'todo': 'Open', 'doing': 'In work', 'done': 'Done'};
    for (final task in next['tasks']) {
      final previous = oldTasks[task['id']];
      if (task['id'] == null ||
          (previous?['state'] == task['state'] &&
              previous?['revision'] == task['revision']))
        continue;
      fresh.add(
        Notice(
          task['project'],
          task['title'],
          previous == null
              ? 'New task'
              : previous['archived'] != task['archived']
              ? (task['archived'] == true ? 'Archived' : 'Restoration')
              : previous['state'] == task['state']
              ? 'Task updated'
              : '${labels[previous['state']]} → ${labels[task["state"]]}',
        ),
      );
    }
    if (fresh.isEmpty) return;
    items.insertAll(0, fresh);
    if (items.length > 50) items.removeRange(50, items.length);
    notifyListeners();
  }
}

class ActivityDialog extends StatefulWidget {
  final ActivityFeed feed;
  final int initialInterval;
  final ValueChanged<int> onInterval;
  const ActivityDialog({
    super.key,
    required this.feed,
    required this.initialInterval,
    required this.onInterval,
  });
  @override
  State<ActivityDialog> createState() => _ActivityDialogState();
}

class _ActivityDialogState extends State<ActivityDialog> {
  late int interval = widget.initialInterval;
  bool problems = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.feed,
    builder: (context, _) {
      final items = widget.feed.items
          .where((n) => !problems || n.problem)
          .toList();
      return Dialog(
        insetPadding: const EdgeInsets.all(14),
        backgroundColor: context.colors.paper,
        shape: const RoundedRectangleBorder(borderRadius: smallRadius),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 650),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr("Communications"),
                        style: geist(21, weight: 700),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr("Close"),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      label(context.tr("Automatically update")),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final n in [5, 15, 30, 0])
                            ChoiceChip(
                              label: Text(n == 0 ? 'Pause' : '$n s'),
                              selected: interval == n,
                              onSelected: (_) {
                                setState(() => interval = n);
                                widget.onInterval(n);
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilterChip(
                            label: Text(context.tr("Only problems")),
                            selected: problems,
                            onSelected: (v) => setState(() => problems = v),
                          ),
                          TextButton(
                            onPressed: widget.feed.unread == 0
                                ? null
                                : () => widget.feed.read(),
                            child: Text(context.tr("All as read")),
                          ),
                        ],
                      ),
                      Divider(
                        color: context.colors.line,
                        thickness: 1,
                        height: 28,
                      ),
                      if (items.isEmpty)
                        Text(
                          problems
                              ? context.tr("No new problems.")
                              : context.tr(
                                  "New test runs and task changes appear here.",
                                ),
                          style: geist(14, color: context.colors.muted),
                        ),
                      for (final item in items)
                        Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                item.problem
                                    ? Icons.error_outline
                                    : item.run
                                    ? Icons.check_circle_outline
                                    : Icons.view_kanban_outlined,
                                color: item.problem
                                    ? context.colors.red
                                    : item.run
                                    ? context.colors.green
                                    : context.colors.ink,
                              ),
                              title: Text(
                                item.title,
                                style: geist(15, weight: item.read ? 400 : 700),
                              ),
                              subtitle: Text(
                                '${item.project}\n${item.detail.split(' → ').map((s) => context.tr(s)).join(' → ')}',
                                style: geist(
                                  12,
                                  color: context.colors.muted,
                                  height: 1.55,
                                ),
                              ),
                              trailing: item.read
                                  ? null
                                  : const Icon(
                                      Icons.circle,
                                      color: gold,
                                      size: 10,
                                    ),
                              onTap: () {
                                widget.feed.read(item);
                                Navigator.pop(context, item);
                              },
                            ),
                            Divider(
                              color: context.colors.line,
                              thickness: 1,
                              height: 12,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr("Latest 50 Events in this tab"),
                  style: geist(12, color: context.colors.muted),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
