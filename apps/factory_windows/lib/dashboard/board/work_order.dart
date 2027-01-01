import 'dart:convert';

import 'package:factory_core/orders.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../automation/agent_run.dart';
import '../appearance/design.dart';
import '../platform/native_hooks.dart' show download, openGithub;

typedef _Row = Map<String, dynamic>;

bool _textRows(Object? rows, List<String> keys) =>
    rows is List &&
    rows.every((row) => row is _Row && keys.every((key) => row[key] is String));

// Validate the full simulation before expanding it. The order digest covers
// the request, while the plan and the SDK inventory travel separately.
void _validatePlan(_Row result, _Row doc) {
  final plan = result['plan'];
  if (plan == null) return;
  if (plan is! _Row ||
      plan['schema'] != 'softwarefactory.order-plan.v1' ||
      plan['approved'] != false ||
      plan['requestedTests'] != doc['tests'] ||
      plan['order'] is! _Row ||
      const [
        'taskId',
        'taskRevision',
        'version',
        'sha256',
        'commit',
      ].any((key) => plan['order'][key] != doc[key])) {
    throw const FormatException();
  }
  final profile = plan['profile'];
  final required = plan['requiredSdks'];
  final missing = result['missingSdks'];
  final conflicts = plan['conflicts'];
  if (profile is! _Row ||
      profile['key'] != doc['project'] ||
      profile['type'] is! String ||
      profile['sha256'] is! String ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(profile['sha256']) ||
      !_textRows(plan['workers'], const ['name', 'reason']) ||
      !_textRows(plan['checks'], const ['name', 'reason']) ||
      conflicts is! List ||
      conflicts.any((v) => v is! String) ||
      required is! List ||
      required.any((v) => v is! String) ||
      missing is! List ||
      !missing.every(required.contains)) {
    throw const FormatException();
  }
}

class WorkOrder extends StatefulWidget {
  const WorkOrder({
    super.key,
    required this.task,
    required this.request,
    required this.editable,
    this.agent = false,
    this.save = download,
  });
  final _Row task;
  final bool editable, agent;
  final Future<String> Function(String, String) request;
  final void Function(String, String) save;
  @override
  State<WorkOrder> createState() => _WorkOrderState();
}

class _WorkOrderState extends State<WorkOrder> {
  late final task = widget.task;
  late final int latest = task['order']?['version'] ?? 0;
  late int version = widget.editable ? 0 : latest;
  _Row? data;
  Map<String, String>? fields;
  String? error;
  bool busy = false, checked = false;

  @override
  void initState() {
    super.initState();
    fetch(version);
  }

  void validate(_Row result, int number, bool exporting) {
    final doc = result['document'] as _Row;
    if (doc['taskId'] != task['id'] ||
        doc['project'] != task['project'] ||
        doc['title'] is! String ||
        !_textRows(result['changes'], const ['label', 'before', 'after'])) {
      throw const FormatException();
    }
    if (number > 0) {
      // Historical versions may predate the current revision of the card.
      verifyOrder(doc);
      final latestDigest = task['order']?['sha256'];
      if (doc['version'] != number ||
          (number == latest &&
              latestDigest != null &&
              doc['sha256'] != latestDigest)) {
        throw const FormatException();
      }
      _validatePlan(result, doc);
      return;
    }
    if (doc['taskRevision'] != task['revision'] ||
        result['errors'] is! List ||
        (result['errors'] as List).any((e) => e is! String) ||
        (fields != null && fields!.entries.any((e) => doc[e.key] != e.value))) {
      throw const FormatException();
    }
    // A draft may lack a checkout or required fields. Only a complete,
    // validated preview can enable an export.
    if ((result['errors'] as List).isEmpty) verifyOrder(doc);
    if (exporting &&
        (result['errors'].isNotEmpty ||
            doc['sha256'] != data!['document']['sha256'])) {
      throw const FormatException();
    }
  }

  Future<void> fetch(int number, {bool exporting = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      checked = false;
      error = null;
    });
    try {
      final body = jsonEncode({
        'action': number > 0
            ? 'orderRead'
            : exporting
            ? 'orderExport'
            : 'orderPreview',
        'project': task['project'],
        'task': task['id'],
        'revision': task['revision'],
        if (number > 0)
          'version': number
        else if (fields != null)
          'fields': fields,
        if (exporting) 'preview': data!['document']['sha256'],
      });
      final result =
          decodeUniqueJson(await widget.request('overview', body)) as _Row;
      if (!mounted) return;
      if (result['error'] != null) {
        setState(() => error = result['error']);
        return;
      }
      validate(result, number, exporting);
      final doc = result['document'] as _Row;
      if (exporting) {
        widget.save(
          'order-${task["id"]}-v${doc["version"]}',
          const JsonEncoder.withIndent('  ').convert(doc),
        );
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        if (number == 0)
          fields ??= {
            for (final key in orderLabels.keys) key: doc[key] as String,
          };
        data = result;
        version = number;
        checked = number == 0;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => error = 'Order not available. Check release and card status.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(String key, String label, String value) {
    final fixed = version > 0 || (key == 'issue' && data?['linked'] == true);
    final field = TextFormField(
      key: ValueKey('order-$version-$key'),
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      minLines: key == 'issue' ? 1 : 2,
      maxLines: key == 'issue' ? 1 : 6,
      maxLength: key == 'issue' ? 10 : 6000,
      readOnly: busy || fixed,
      onChanged: fixed
          ? null
          : (text) => setState(() {
              fields![key] = text;
              checked = false;
              error = null;
            }),
    );
    if (!kIsWeb || !fixed) return field;
    // The web renderer advertises even a read-only field as an editable
    // empty textarea. Keep selection and layout, announce the stored value.
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label · $value',
      child: field,
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = data?['document'] as _Row?;
    final shown = version == 0 ? fields : doc;
    final issues = data?['errors'] as List? ?? [];
    final changes = data?['changes'] as List? ?? [];
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
      title: Text(context.tr("Work order · Card #{0}", [task["id"]])),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (latest > 0)
                DropdownButton<int>(
                  value: version,
                  isExpanded: true,
                  items: [
                    if (widget.editable)
                      DropdownMenuItem(
                        value: 0,
                        child: Text(context.tr("Design process")),
                      ),
                    for (int i = latest; i > 0; i--)
                      DropdownMenuItem(value: i, child: Text('Version $i')),
                  ],
                  onChanged: busy
                      ? null
                      : (v) {
                          if (v != null) fetch(v);
                        },
                ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                liveMessage(
                  context.tr(error!),
                  urgent: true,
                  style: TextStyle(color: context.colors.red),
                ),
              if (doc != null && shown != null) ...[
                Text(doc['title'], style: geist(17, weight: 650)),
                Text(
                  context.tr("{0} · {1} · Card revision {2}", [
                    doc["project"],
                    doc["repository"],
                    doc["taskRevision"],
                  ]),
                ),
                copyableText(
                  'Git · ${doc["commit"] ?? context.tr("Working copy missing")}',
                ),
                if (version > 0 && data?['plan'] != null)
                  _Simulation(
                    key: ValueKey(version),
                    plan: data!['plan'],
                    missing: data!['missingSdks'],
                  ),
                for (final entry in orderLabels.entries)
                  _field(entry.key, context.tr(entry.value), shown[entry.key]),
                if (RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(shown['issue']))
                  TextButton(
                    onPressed: () => openGithub(
                      'https://github.com/${doc["repository"]}/issues/${shown["issue"]}',
                    ),
                    child: Text(
                      context.tr("Quell-Issue #{0} Open ↗", [shown["issue"]]),
                    ),
                  ),
                if (!checked && version == 0)
                  Text(context.tr("Checking changes before export.")),
                if (checked || version > 0) ...[
                  for (final issue in issues)
                    liveMessage(
                      issue,
                      urgent: true,
                      style: TextStyle(color: context.colors.red),
                    ),
                  if (issues.isEmpty)
                    copyableText(
                      'v${doc["version"]} · SHA-256 ${doc["sha256"]}',
                    ),
                  if (changes.isNotEmpty)
                    Text(
                      context.tr("Changes compared to v{0}", [
                        doc["version"] - 1,
                      ]),
                      style: geist(16, weight: 650),
                    ),
                  for (final change in changes) ...[
                    Text(change['label'], style: geist(15, weight: 600)),
                    Text(
                      context.tr("Before · {0}", [change["before"]]),
                      style: geist(14, color: context.colors.muted),
                    ),
                    Text(
                      context.tr("Now · {0}", [change["after"]]),
                      style: geist(14, color: gold),
                    ),
                  ],
                ],
                Text(
                  context.tr(
                    "The export stores the version locally. GitHub and Warp remain unchanged.",
                  ),
                ),
                if (widget.agent && version > 0 && version == latest)
                  AgentRunPanel(
                    key: ValueKey('agent-$version'),
                    order: doc,
                    request: widget.request,
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: Text(context.tr("Close")),
        ),
        if (version == 0 && widget.editable) ...[
          OutlinedButton(
            onPressed: busy ? null : () => fetch(0),
            child: Text(context.tr("Preview check")),
          ),
          FilledButton(
            onPressed: busy || !checked || issues.isNotEmpty
                ? null
                : () => fetch(0, exporting: true),
            child: Text(context.tr("Export JSON")),
          ),
        ],
      ],
    );
  }
}

class _Simulation extends StatelessWidget {
  const _Simulation({super.key, required this.plan, required this.missing});

  final _Row plan;
  final List missing;

  @override
  Widget build(BuildContext context) {
    final order = plan['order'];
    final profile = plan['profile'];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(
        context.tr("Test run · v{0} · {1} Worker", [
          order["version"],
          plan["workers"].length,
        ]),
        style: geist(16, color: gold),
      ),
      children: [
        Text(context.tr("Simulation without execution or release")),
        copyableText(context.tr("Order · {0}", [order["sha256"]])),
        copyableText(
          context.tr("Profile · {0} · {1} · {2}", [
            profile["key"],
            profile["type"],
            profile["sha256"],
          ]),
        ),
        for (final reason in plan['conflicts'])
          Text(
            context.tr("Conflict · {0}", [reason]),
            style: TextStyle(color: context.colors.red),
          ),
        if (plan['requiredSdks'].isNotEmpty)
          Text(
            context.tr("Required SDKs · {0}", [
              plan["requiredSdks"].join(", "),
            ]),
          ),
        if (missing.isNotEmpty)
          Text(
            context.tr("Missing on the host · {0}", [missing.join(", ")]),
            style: TextStyle(color: context.colors.red),
          ),
        for (final group in ['workers', 'checks']) ...[
          const SizedBox(height: 12),
          Text(
            group == 'workers' ? 'Worker' : context.tr("Test plan"),
            style: geist(16, weight: 650),
          ),
          for (final item in plan[group]) ...[
            copyableText(item['name'], style: geist(14, color: gold)),
            Text(item['reason']),
          ],
        ],
        Text(context.tr("Required tests · {0}", [plan["requestedTests"]])),
      ],
    );
  }
}
