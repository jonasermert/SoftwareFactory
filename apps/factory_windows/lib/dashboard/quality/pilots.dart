import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart';

typedef _Map = Map<String, dynamic>;
const states = {
  'no-pr': 'PR missing',
  'unavailable': 'GitHub or report not available',
  'spec-only': 'Testing specifications',
  'implementation': 'Implementation released',
  'spec-unapproved': 'Spec release missing',
  'spec-required': 'Check the specification',
  'wrong-target': 'Wrong target',
  'issue-required': 'Issue reference missing',
  'closed': 'PR closed',
  'draft': 'Draft',
  'waiting': 'Waiting for predecessors',
  'review-required': 'Review is missing',
  'report-required': 'Test report missing',
  'invalid-report': 'Invalid report',
  'ready-for-human': 'Pending acceptance',
  'accepted': 'Deducted',
  'awaiting-merge': 'Merge pending',
  'premature-merge': 'Early integrated',
  'order-violation': 'Order injured',
  'expired': 'Expired status',
  'revise': 'Revision requested',
  'stop': 'Stops',
  'approve': 'Approved',
};

class PilotPanel extends StatefulWidget {
  const PilotPanel({super.key, required this.request, required this.role});
  final Future<String> Function(String, String) request;
  final String role;
  @override
  State<PilotPanel> createState() => _PilotState();
}

class _PilotState extends State<PilotPanel> {
  _Map? data;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([_Map payload = const {'action': 'list'}]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      data = null;
    });
    try {
      final raw = await widget.request('pilots', jsonEncode(payload));
      if (!mounted) return;
      if (raw == 'conflict') {
        error = 'The status has changed. Please reload and check again.';
      } else {
        data = jsonDecode(raw) as _Map;
      }
    } catch (_) {
      error = 'Pilot data not available. Check connection and access to both projects.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> decide(_Map row) async {
    final revision = data!['revision'];
    String reason = '', verdict = 'revise';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            row['action'] == 'spec'
                ? context.tr("Testing specifications")
                : context.tr("Checking implementation"),
          ),
          scrollable: true,
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row['repository'], style: geist(16, weight: 600)),
                SelectableText(row['head'], style: geist(12, mono: true)),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    "Local decision for this stand. No merge is triggered.",
                  ),
                ),
                DropdownButton<String>(
                  isExpanded: true,
                  value: verdict,
                  items: [
                    DropdownMenuItem(
                      value: 'revise',
                      child: Text(context.tr("Revise")),
                    ),
                    DropdownMenuItem(
                      value: 'stop',
                      child: Text(context.tr("Stop")),
                    ),
                    DropdownMenuItem(
                      value: 'approve',
                      child: Text(context.tr("Approve")),
                    ),
                  ],
                  onChanged: (v) => update(() => verdict = v!),
                ),
                TextField(
                  decoration: InputDecoration(labelText: context.tr("Reason")),
                  maxLines: 3,
                  maxLength: 500,
                  onChanged: (v) => update(() => reason = v.trim()),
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
              onPressed: reason.isEmpty ? null : () => Navigator.pop(ctx, true),
              child: Text(context.tr("Save decision")),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted)
      await load({
        'action': row['action'],
        'project': row['project'],
        'revision': revision,
        'reason': reason,
        'verdict': verdict,
      });
  }

  @override
  Widget build(BuildContext context) {
    final rows = (data?['projects'] as List? ?? []).cast<_Map>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 18,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(context.tr("Pilot acceptance"), style: geist(25, weight: 700)),
            OutlinedButton.icon(
              onPressed: busy ? null : () => load(),
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(context.tr("Loading stand")),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          liveMessage(
            context.tr(error!),
            style: geist(15, color: context.colors.red),
          ),
        if (data != null && rows.isEmpty)
          SelectableText(
            context.tr(
              "No pilot stand yet. Im Terminal factory campaign refresh campaigns/regression-pilot.yaml Execution.",
            ),
          ),
        if (rows.isNotEmpty) ...[
          label(
            context.tr("{0}  /  {1} of {2} accepted", [
              data!['id'],
              rows.where((r) => r['status'] == 'accepted').length,
              rows.length,
            ]),
          ),
          const SizedBox(height: 8),
          Text(data!['contract'], style: geist(15)),
          const SizedBox(height: 8),
          Text(
            context.tr("Fetch · {0} UTC", [
              DateTime.fromMillisecondsSinceEpoch(
                data!['checked'] * 1000,
                isUtc: true,
              ).toString().substring(0, 16),
            ]),
            style: geist(13, color: context.colors.muted, mono: true),
          ),
          const SizedBox(height: 16),
          for (final (i, row) in rows.indexed) card(i, row),
          if (data!['complete'] == true)
            SelectableText(context.tr("Pilot test · {0}", [data!['evidence']])),
          Text(
            context.tr(
              "Loading stand reads the local snapshot. Sync GitHub from the terminal with factory campaign refresh. Decisions are blocked one hour after retrieval.",
            ),
          ),
        ],
      ],
    );
  }

  Widget card(int i, _Map row) {
    final repo = row['repository'], status = row['status'];
    final editable =
        row['action'] != null && ['admin', 'operator'].contains(widget.role);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              label('0${i + 1}'),
              Text(repo, style: geist(18, weight: 650)),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: editable ? gold : context.colors.mist,
                  borderRadius: smallRadius,
                ),
                child: Text(
                  context.tr(states[status] ?? status),
                  style: geist(
                    13,
                    weight: 600,
                    color: status == 'accepted'
                        ? context.colors.green
                        : context.colors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(row['scope']),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              Text(
                context.tr("Target · {0}", [row['base']]),
                style: geist(13, mono: true, color: context.colors.muted),
              ),
              if (row['head'] != null)
                Tooltip(
                  message: row['head'],
                  child: Text(
                    "HEAD · ${row['head'].substring(0, 10)}",
                    style: geist(13, mono: true, color: context.colors.muted),
                  ),
                ),
              if (row['steps'] != null)
                Text(context.tr("{0} Passed test steps", [row['steps']])),
              if (row['coverage'] != null)
                Text(context.tr("Coverage {0} %", [row['coverage']])),
              if (row['waiting'].isNotEmpty)
                Text(
                  context.tr("Dependent on {0}", [row['waiting'].join(', ')]),
                  style: geist(13, color: context.colors.muted),
                ),
            ],
          ),
          for (final decision in [row['specDecision'], row['decision']])
            if (decision != null)
              Text(
                "${decision['actor']} · ${states[decision['verdict']]} · ${decision['reason']}",
              ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              if (row['issue'] != null)
                TextButton(
                  onPressed: () => openGithub(
                    "https://github.com/$repo/issues/${row['issue']}",
                  ),
                  child: Text("Issue #${row['issue']} ↗"),
                ),
              if (row['pr'] != null)
                TextButton(
                  onPressed: () =>
                      openGithub("https://github.com/$repo/pull/${row['pr']}"),
                  child: Text("PR #${row['pr']} ↗"),
                ),
              if (row['spec'] != null)
                TextButton(
                  onPressed: () => openGithub(
                    "https://github.com/$repo/commit/${row['spec']}",
                  ),
                  child: Text(context.tr("Spec-Commit ↗")),
                ),
              if (editable)
                FilledButton(
                  onPressed: () => decide(row),
                  child: Text(context.tr("Decision-making")),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
