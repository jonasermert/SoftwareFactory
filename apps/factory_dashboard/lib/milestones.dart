part of 'tasks.dart';

class MilestoneProgress extends StatelessWidget {
  const MilestoneProgress(this.plan, {super.key});
  final _Row plan;
  @override
  Widget build(BuildContext context) {
    final total = plan['total'] as int;
    final done = plan['done'] as int;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${plan["goal"]} · ${plan["project"]}${plan["closed"] == true ? context.tr(" · Completed") : ""}',
            style: geist(17, weight: 650),
          ),
          Text(
            '${plan["start"]} – ${plan["end"]}',
            style: geist(13, color: context.colors.muted),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: total == 0 ? 0 : done / total,
            color: gold,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            children: [
              Text(
                total == 0
                    ? context.tr("No active cards")
                    : context.tr("{0} of {1} done", [done, total]),
              ),
              Text(context.tr("{0} Overdue", [plan["overdue"]])),
              Text(context.tr("{0} blocked", [plan["blocked"]])),
              Text(context.tr("{0} archived", [plan["archived"]])),
            ],
          ),
        ],
      ),
    );
  }
}

class _Planning extends StatelessWidget {
  const _Planning(this.panel, this.filter, this.select);
  final TaskPanel panel;
  final String filter;
  final ValueChanged<String> select;

  Future<void> open(
    BuildContext context, {
    _Row? plan,
    bool closing = false,
  }) async {
    final payload = await showDialog<_Row>(
      context: context,
      builder: (_) => _PlanDialog(panel, plan, closing),
    );
    if (payload != null && context.mounted) await panel.save(payload);
  }

  @override
  Widget build(BuildContext context) {
    final plans = panel.milestones!;
    final current = plans
        .where((p) => p['id'].toString() == filter)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr("Sprint planning"), style: geist(18, weight: 700)),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: _select(filter, {
                '': context.tr('All cards'),
                'backlog': 'Backlog',
                for (final p in plans)
                  p['id'].toString():
                      '${p["goal"]} · ${p["project"]} #${p["id"]}${p["closed"] == true ? context.tr(" · Completed") : ""}',
              }, select),
            ),
            if (!panel.readOnly && panel.projects.isNotEmpty)
              OutlinedButton(
                onPressed: panel.busy ? null : () => open(context),
                child: Text(context.tr("New milestone")),
              ),
          ],
        ),
        if (current != null) ...[
          MilestoneProgress(current),
          if (!panel.readOnly && current['closed'] != true)
            Wrap(
              spacing: 10,
              children: [
                OutlinedButton(
                  onPressed: panel.busy
                      ? null
                      : () => open(context, plan: current),
                  child: Text(context.tr("Edit")),
                ),
                FilledButton(
                  onPressed: panel.busy
                      ? null
                      : () => open(context, plan: current, closing: true),
                  child: Text(context.tr("Check completion")),
                ),
              ],
            ),
        ] else if (filter.isEmpty)
          for (final plan in plans.where((p) => p['closed'] != true))
            InkWell(
              onTap: () => select(plan['id'].toString()),
              child: MilestoneProgress(plan),
            ),
        const Divider(),
      ],
    );
  }
}

class _PlanDialog extends StatefulWidget {
  const _PlanDialog(this.panel, this.plan, this.closing);
  final TaskPanel panel;
  final _Row? plan;
  final bool closing;
  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  late final plan = widget.plan;
  late final panel = widget.panel;
  late String project =
      plan?['project'] ?? panel.project ?? panel.projects.first['key'];
  late String goal = plan?['goal'] ?? '',
      start = plan?['start'] ?? '',
      end = plan?['end'] ?? '';
  String target = '';
  late final ids = <int>{
    for (final t in panel.rows)
      if (plan != null &&
          t['milestone'] == plan!['id'] &&
          t['archived'] != true)
        t['id'] as int,
  };

  bool valid(String value) {
    final parsed = DateTime.tryParse(value);
    return parsed != null &&
        parsed.year > 0 &&
        parsed.toIso8601String().split('T').first == value;
  }

  void submit() {
    final dest = panel.milestones!
        .where((p) => p['id'].toString() == target)
        .firstOrNull;
    Navigator.pop(context, <String, dynamic>{
      'project': project,
      'milestone': plan?['id'],
      'token': plan?['token'],
      if (widget.closing) ...{
        'action': 'closeMilestone',
        'confirm': true,
        'target': dest?['id'],
        'targetToken': dest?['token'],
      } else ...{
        'action': 'saveMilestone',
        'goal': goal.trim(),
        'start': start,
        'end': end,
        'cards': [
          for (final t in panel.rows)
            if (ids.contains(t['id'])) _ref(t),
        ],
      },
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        goal.trim().isNotEmpty &&
        goal.trim().runes.length <= 140 &&
        valid(start) &&
        valid(end) &&
        start.compareTo(end) <= 0;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
      title: Text(
        widget.closing
            ? context.tr("Check completion")
            : plan == null
            ? context.tr("New milestone")
            : context.tr("Processing of milestones"),
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.closing) ...[
                MilestoneProgress(plan!),
                Text(
                  context.tr("{0} Transferring open cards", [
                    plan!["pending"].length,
                  ]),
                ),
                for (final t in panel.rows)
                  if (plan!['pending'].contains(t['id']))
                    Text(
                      '#${t["id"]} ${t["title"]}${t["blocked"] == true ? context.tr(" · Blocked") : ""}',
                    ),
                Text(context.tr("Filed and archived cards remain assigned.")),
                if (plan!['pending'].isNotEmpty) ...[
                  label(context.tr("Objective of carry-over")),
                  _select(target, {
                    '': context.tr('Back to the backlog'),
                    for (final p in panel.milestones!)
                      if (!p['closed'] &&
                          p['project'] == project &&
                          (p['start'] as String).compareTo(end) > 0)
                        p['id'].toString():
                            '${p["goal"]} · ${p["start"]} #${p["id"]}',
                  }, (v) => setState(() => target = v)),
                ],
              ] else ...[
                if (plan == null && panel.project == null)
                  _select(
                    project,
                    {for (final p in panel.projects) p['key']: p['key']},
                    (v) => setState(() {
                      project = v;
                      ids.clear();
                    }),
                  ),
                TextFormField(
                  initialValue: goal,
                  maxLength: 140,
                  decoration: _boardInput(
                    context,
                    context.tr("Delivery target"),
                    goal.trim(),
                    140,
                  ),
                  onChanged: (v) => setState(() => goal = v),
                ),
                TextFormField(
                  initialValue: start,
                  decoration: InputDecoration(
                    labelText: context.tr("Starting date · JJJJ-MM-TT"),
                  ),
                  onChanged: (v) => setState(() => start = v),
                ),
                TextFormField(
                  initialValue: end,
                  decoration: InputDecoration(
                    labelText: context.tr("End date · JJJJ-MM-TT"),
                  ),
                  onChanged: (v) => setState(() => end = v),
                ),
                if (end.isNotEmpty &&
                    (!valid(start) || !valid(end) || start.compareTo(end) > 0))
                  liveMessage(
                    context.tr("Check period"),
                    urgent: true,
                    style: TextStyle(color: context.colors.red),
                  ),
                Text(
                  context.tr(
                    "Selecting active cards. De-selected cards go back to the backlog.",
                  ),
                ),
                for (final t in panel.rows)
                  if (t['project'] == project &&
                      t['archived'] != true &&
                      (t['milestone'] == null || t['milestone'] == plan?['id']))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: ids.contains(t['id']),
                      title: Text('#${t["id"]} ${t["title"]}'),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          ids.add(t['id']);
                        } else {
                          ids.remove(t['id']);
                        }
                      }),
                    ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr("Cancel")),
        ),
        FilledButton(
          onPressed: ready ? submit : null,
          child: Text(
            widget.closing
                ? context.tr("Confirm closeout")
                : context.tr("Save planning"),
          ),
        ),
      ],
    );
  }
}
