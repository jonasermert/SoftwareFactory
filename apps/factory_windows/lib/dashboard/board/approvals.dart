import 'dart:convert';

import 'package:factory_core/orders.dart' show decodeUniqueJson;
import 'package:material_ui/material_ui.dart';

import 'package:factory_dashboard/board/approval_response.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart' show openGithub;
import '../automation/operations.dart';

typedef _Row = Map<String, dynamic>;
const _stages = {'spec': 'Specifications', 'review': 'Review'};
const _labels = {
  'pending': 'Open',
  'stale': 'Stale',
  'approve': 'Approved',
  'revise': 'Revision',
  'stop': 'Stops',
};
const _fields = {
  'goal': 'Target',
  'scope': 'Scope',
  'criteria': 'Acceptance criteria',
  'limits': 'Boundaries',
  'tests': 'Required tests',
};

class Approvals extends StatefulWidget {
  const Approvals({
    super.key,
    required this.request,
    this.project,
    this.account,
  });
  final Future<String> Function(String, String) request;
  final String? project;
  final String? account;
  @override
  State<Approvals> createState() => _ApprovalsState();
}

class _ApprovalsState extends State<Approvals> {
  late String project = widget.project ?? '';
  String stage = '', message = '';
  bool busy = false, only = false;
  List<_Row> items = [];
  @override
  void initState() {
    super.initState();
    fetch();
  }

  Future<_Row> send(_Row body) async {
    final data = decodeUniqueJson(
      await widget.request('overview', jsonEncode(body)),
    ) as _Row;
    if (data['error'] != null) throw StateError(data['error']);
    return data;
  }

  Future<void> fetch([_Row? vote]) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
      items = [];
    });
    try {
      if (vote != null) {
        try {
          final receipt = await send(vote);
          if (receipt['saved'] != true) throw const FormatException();
          message = 'Decision stored.';
        } catch (_) {
          message = 'Failed decision. Re-check status and eligibility.';
        }
      }
      if (!mounted) return;
      final data = await send({'action': 'approvals'});
      items = approvalItems(data, account: widget.account);
    } catch (_) {
      message = 'Releases not available. Please reload.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget filter(
    String label,
    String value,
    Map<String, String> choices,
    ValueChanged<String> change,
  ) => Semantics(
    label: context.tr(label),
    child: DropdownButton<String>(
      isExpanded: true,
      value: value,
      items: [
        for (final option in choices.entries)
          DropdownMenuItem(
            value: option.key,
            child: Text(
              _stages.containsKey(option.key)
                  ? context.tr(option.value)
                  : option.value,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) setState(() => change(v));
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visible = items
        .where(
          (r) =>
              (project.isEmpty || r['document']['project'] == project) &&
              (stage.isEmpty || r['stage'] == stage) &&
              (!only || r['status'] == 'pending'),
        )
        .toList();
    final projects = <String>{
      if (project.isNotEmpty) project,
      for (final r in items) r['document']['project'] as String,
    };
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
      title: Text(context.tr("Approval center")),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) =>
                      Operations(request: widget.request, initial: project),
                ),
                child: Text(context.tr("Operations")),
              ),
              Text(context.tr("Local decisions · No automatic start or merge")),
              filter('Release project', project, {
                '': context.tr("All projects"),
                for (final p in projects) p: p,
              }, (v) => project = v),
              filter('Decision type', stage, {
                '': context.tr("All decision types"),
                ..._stages,
              }, (v) => stage = v),
              FilterChip(
                label: Text(context.tr("Open only")),
                selected: only,
                onSelected: (v) => setState(() => only = v),
              ),
              if (message.isNotEmpty)
                liveMessage(
                  context.tr(message),
                  urgent: message != 'Decision stored.',
                ),
              if (busy)
                const LinearProgressIndicator()
              else ...[
                Text(
                  context.tr("{0} open · {1} Contracts", [
                    visible.where((r) => r["status"] == "pending").length,
                    visible.length,
                  ]),
                ),
                if (visible.isEmpty) Text(context.tr("No suitable orders.")),
                for (final r in visible)
                  _Decision(key: ValueKey(r['token']), row: r, submit: fetch),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => fetch(),
          child: Text(context.tr("Reload")),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr("Close")),
        ),
      ],
    );
  }
}

class _Decision extends StatefulWidget {
  const _Decision({super.key, required this.row, required this.submit});
  final _Row row;
  final ValueChanged<_Row> submit;
  @override
  State<_Decision> createState() => _DecisionState();
}

class _DecisionState extends State<_Decision> {
  String reason = '', evidence = '';
  @override
  Widget build(BuildContext context) {
    final r = widget.row, d = r['document'], review = r['stage'] == 'review';
    Widget heading(String s) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(s, style: geist(15, weight: 650, color: gold)),
    );
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(
        '${context.tr(_stages[r["stage"]] ?? 'Unknown')} · ${context.tr(_labels[r["status"]] ?? 'Unknown')}',
        style: geist(16, color: gold),
      ),
      subtitle: Text(
        '${d["project"]} #${d["taskId"]} · ${d["title"]} · v${d["version"]}',
      ),
      children: [
        Text(
          context.tr("Author · {0} · Issue #{1} · Card revision {2}", [
            r["author"] ?? context.tr("Unknown"),
            d["issue"],
            d["taskRevision"],
          ]),
        ),
        copyableText('Commit · ${d["commit"]}'),
        copyableText('SHA-256 · ${d["sha256"]}'),
        for (final s in r['blocked'])
          Text(s, style: TextStyle(color: context.colors.red)),
        for (final field in _fields.entries) ...[
          heading(context.tr(field.value)),
          Text(d[field.key]),
        ],
        if (r['changes'].isNotEmpty)
          heading(context.tr("Amendments to v{0}", [d["version"] - 1])),
        for (final c in r['changes']) ...[
          Text(c['label']),
          Text(context.tr("Before · {0}", [c["before"]])),
          Text(context.tr("Now · {0}", [c["after"]])),
        ],
        for (final q in r['quality'] ?? []) ...[
          TextButton(
            onPressed: () => openGithub(q['url']),
            child: Text(context.tr("{0} · Evidence ↗", [q["title"]])),
          ),
          for (final line in q['lines']) Text(line),
        ],
        if (r['pending'].isNotEmpty) heading(context.tr("Pending evidence")),
        for (final s in r['pending']) Text(s),
        if (r['history'].isNotEmpty)
          heading(context.tr("Decision-making process")),
        for (final h in r['history']) ...[
          Text(
            'v${h["version"]} · ${context.tr(_stages[h["stage"]] ?? 'Unknown')} · ${context.tr(_labels[h["verdict"]] ?? 'Unknown')}',
          ),
          Text('${h["actor"]} · ${h["created"]} UTC'),
          copyableText('${h["head"]} · ${h["sha"]}'),
          Text(h['reason']),
          if (h['evidence'].isNotEmpty)
            Text(context.tr("Evidence · {0}", [h["evidence"]])),
        ],
        if (r['canDecide'] == true) ...[
          TextFormField(
            initialValue: reason,
            decoration: InputDecoration(labelText: context.tr("Reason")),
            maxLength: 500,
            maxLines: 2,
            onChanged: (v) => setState(() => reason = v),
          ),
          if (review)
            TextFormField(
              initialValue: evidence,
              decoration: InputDecoration(
                labelText: context.tr("Test demonstration for release"),
              ),
              maxLength: 1000,
              maxLines: 2,
              onChanged: (v) => setState(() => evidence = v),
            ),
          Wrap(
            spacing: 8,
            children: [
              for (final choice in const {
                'approve': 'Approve',
                'revise': 'Revise',
                'stop': 'Stop',
              }.entries)
                OutlinedButton(
                  onPressed:
                      reason.trim().isEmpty ||
                          reason.runes.length > 500 ||
                          evidence.runes.length > 1000 ||
                          (review &&
                              choice.key == 'approve' &&
                              evidence.trim().isEmpty)
                      ? null
                      : () => widget.submit({
                          'action': 'decide',
                          'task': d['taskId'],
                          'project': d['project'],
                          'stage': r['stage'],
                          'token': r['token'],
                          'reason': reason,
                          'evidence': evidence,
                          'verdict': choice.key,
                        }),
                  child: Text(context.tr(choice.value)),
                ),
            ],
          ),
        ] else if (r['status'] == 'pending')
          Text(
            context.tr(
              "Another account with admin or operator role must decide.",
            ),
          ),
      ],
    );
  }
}
