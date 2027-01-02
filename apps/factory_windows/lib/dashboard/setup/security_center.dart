import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'dependency_manager.dart';
import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;
const _levels = {
  'CRITICAL': 'Critical',
  'HIGH': 'High',
  'MODERATE': 'Medium',
  'LOW': 'Low',
  'UNKNOWN': 'Unknown',
};

// Validate the full report before exposing any update actions. A broken
// finding must neither render a false all-clear nor retain the last preview.
bool _validReport(dynamic data) {
  bool text(dynamic value) => value is String && value.trim().isNotEmpty;
  bool strings(dynamic value) => value is List && value.every(text);
  if (data is! _Map || data['rows'] is! List) return false;
  for (final stamp in [data['scanned'], data['fetched']]) {
    if (stamp != null &&
        (stamp is! String ||
            stamp.length < 16 ||
            DateTime.tryParse(stamp) == null))
      return false;
  }
  for (final row in data['rows']) {
    if (row is! _Map ||
        !text(row['repository']) ||
        row['findings'] is! List ||
        (row['checked'] != null && row['checked'] is! int))
      return false;
    for (final finding in row['findings']) {
      if (finding is! _Map ||
          !text(finding['id']) ||
          !text(finding['name']) ||
          !text(finding['version']) ||
          finding['summary'] is! String ||
          !strings(finding['cves']) ||
          !strings(finding['fixed']))
        return false;
      if (finding['upgradable'] == true &&
          (!text(row['key']) ||
              !text(row['directory']) ||
              row['error'] != null ||
              finding['direct'] != true))
        return false;
    }
  }
  return true;
}

class SecurityCenter extends StatefulWidget {
  const SecurityCenter({super.key, required this.request});
  final Future<String> Function(String, String) request;
  @override
  State<SecurityCenter> createState() => _SecurityCenterState();
}

class _SecurityCenterState extends State<SecurityCenter> {
  Timer? timer;
  _Map? data;
  String query = '', filter = 'All';
  bool error = false, loading = false;
  bool get busy => loading || data?['running'] == true;
  @override
  void initState() {
    super.initState();
    load('security');
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load(String action) async {
    if (loading) return;
    timer?.cancel();
    setState(() => loading = true);
    try {
      final result = jsonDecode(
        await widget.request('overview', jsonEncode({'action': action})),
      );
      if (!_validReport(result)) throw const FormatException();
      data = result;
      error = false;
    } catch (_) {
      error = true;
      data = null;
    } finally {
      if (mounted) {
        setState(() => loading = false);
        timer = Timer(
          Duration(seconds: data?['running'] == true ? 1 : 60),
          () => load('securityStatus'),
        );
      }
    }
  }

  Future<void> update(_Map project, _Map finding) async {
    timer?.cancel();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PackageUpgrade(
        request: widget.request,
        project: project,
        security: true,
        package: {'name': finding['name'], 'current': finding['version']},
      ),
    );
    if (mounted) await load('securityStatus');
  }

  Widget stat(String number, String name) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(number, style: geist(25, weight: 700, color: gold)),
      Text(context.tr(name), style: geist(13, color: context.colors.paper)),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final rows = (data?['rows'] as List? ?? []).cast<_Map>();
    final findings = [
      for (final row in rows)
        for (final f in (row['findings'] as List).cast<_Map>()) (row, f),
    ];
    final cves = {for (final f in findings) ...f.$2['cves'] as List};
    final critical = findings
        .where((p) => {'CRITICAL', 'HIGH'}.contains(p.$2['severity']))
        .length;
    final status = data?['status'];
    final hits =
        findings.where((p) {
          final (r, f) = p;
          final text = '${r["repository"]} ${f["name"]} ${f["id"]} ${f["cves"]}'
              .toLowerCase();
          return text.contains(query) &&
              switch (filter) {
                'High / Critical' => {
                  'HIGH',
                  'CRITICAL',
                }.contains(f['severity']),
                'With CVE' => (f['cves'] as List).isNotEmpty,
                'Indirect' => f['direct'] != true,
                _ => true,
              };
        }).toList()..sort(
          (a, b) => _levels.keys
              .toList()
              .indexOf(a.$2['severity'])
              .compareTo(_levels.keys.toList().indexOf(b.$2['severity'])),
        );
    final complete = data?['stale'] == false && status == 'current';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(context.tr("Security Center"), style: geist(24, weight: 700)),
            OutlinedButton.icon(
              onPressed: busy ? null : () => load('securityRefresh'),
              icon: const Icon(Icons.refresh),
              label: Text(context.tr("Refresh OSV")),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (busy) const LinearProgressIndicator(color: gold),
        if (error)
          liveMessage(
            context.tr("Test not achievable. Please try again."),
            urgent: true,
          ),
        if (data != null) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: context.colors.ink,
              borderRadius: smallRadius,
            ),
            child: Wrap(
              spacing: 32,
              runSpacing: 12,
              children: [
                stat(
                  '${rows.where((r) => r["error"] == null).length} / ${rows.length}',
                  context.tr("Lock files checked"),
                ),
                stat('${findings.length}', context.tr("Findings")),
                stat('${cves.length}', 'CVEs'),
                stat('$critical', context.tr("High or critical")),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!busy && status != 'current')
            Text(switch (status) {
              'empty' => context.tr("Please assign a Flutter checkout."),
              'cached' => context.tr(
                "OSV not available. Saved messages are displayed.",
              ),
              'idle' => context.tr("No exam available yet."),
              _ => context.tr("No valid OSV data. Risks are unknown."),
            }, style: geist(14, weight: 600, color: context.colors.red)),
          if (data?['scanned'] != null)
            Text(
              context.tr("Local reconciliation · {0} UTC", [
                data!["scanned"]
                    .toString()
                    .substring(0, 16)
                    .replaceFirst("T", " "),
              ]),
            ),
          if (data?['fetched'] != null)
            Text(
              context.tr("OSV · Pub · fetched {0} UTC{1}", [
                data!["fetched"]
                    .toString()
                    .substring(0, 16)
                    .replaceFirst("T", " "),
                data!["stale"] == true ? context.tr(" · stale") : "",
              ]),
            ),
          Text(
            context.tr(
              "Local comparison with pubspec.lock. Only packages from pub.dev are checked. The risk level is derived from the safety message. Missing hits are not a security guarantee.",
            ),
            style: geist(13, color: context.colors.muted, height: 1.45),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: context.tr("Project, package, CVE or GHSA"),
                  ),
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                ),
              ),
              for (final f in [
                'All',
                'High / Critical',
                'With CVE',
                'Indirect',
              ])
                ChoiceChip(
                  label: Text(context.tr(f)),
                  selected: filter == f,
                  onSelected: (_) => setState(() => filter = f),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (hits.isEmpty &&
              complete &&
              !busy &&
              rows.any((r) => (r['checked'] ?? 0) > 0))
            Text(
              findings.isEmpty
                  ? context.tr("No known hits in the tested packages.")
                  : context.tr("No hits for this selection."),
            ),
          for (final (row, f) in hits)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.colors.panel,
                borderRadius: smallRadius,
                border: Border.all(color: context.colors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row['repository'],
                    style: geist(13, color: context.colors.muted),
                  ),
                  Wrap(
                    spacing: 14,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${f["name"]} · ${f["version"]}',
                        style: geist(17, weight: 700),
                      ),
                      Text(
                        context.tr(_levels[f['severity']] ?? 'Unknown'),
                        style: geist(
                          14,
                          weight: 700,
                          color: {'HIGH', 'CRITICAL'}.contains(f['severity'])
                              ? context.colors.red
                              : context.colors.ink,
                        ),
                      ),
                    ],
                  ),
                  SelectableText(
                    [f['id'], ...f['cves']].join(' · '),
                    style: geist(13, mono: true),
                  ),
                  Text(f['summary']),
                  Text(
                    (f['fixed'] as List).isEmpty
                        ? context.tr("No corrections are given.")
                        : context.tr(
                            "Correction according to the message · {0}",
                            [f["fixed"].join(", ")],
                          ),
                  ),
                  SelectableText(
                    'https://osv.dev/vulnerability/${f["id"]}',
                    style: geist(12, color: context.colors.muted),
                  ),
                  if (f['upgradable'] == true && data!['tools'] == true)
                    FilledButton(
                      onPressed: complete && !busy
                          ? () => update(row, f)
                          : null,
                      child: Text(context.tr("Checking security update")),
                    )
                  else
                    Text(
                      f['direct'] == true
                          ? context.tr(
                              "Check version limit and package source manually.",
                            )
                          : context.tr(
                              "Indirect dependence · find and update the parent package with flutter pub deps.",
                            ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          label(context.tr("Test scope")),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${r["repository"]} · ${r["error"] == "lock"
                    ? context.tr("Check checkout or lock file")
                    : r["error"] != null
                    ? context.tr("Not tested")
                    : context.tr("{0} verified · {1} excluded · {2} Findings", [r["checked"], r["skipped"], r["findings"].length])}',
              ),
            ),
        ],
      ],
    );
  }
}
