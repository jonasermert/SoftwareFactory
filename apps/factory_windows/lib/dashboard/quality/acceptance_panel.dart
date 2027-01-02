import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;

const _checks = {
  'build': 'Web build',
  'http': 'HTTP',
  'chromium': 'Chromium',
  'firefox': 'Firefox',
  'webkit': 'WebKit',
  'amd64': 'Docker · AMD64',
  'arm64': 'Docker · ARM64',
};
const _states = {
  'passed': 'Passed',
  'failed': 'Failed',
  'skipped': 'Skipped',
  'incomplete': 'Incomplete',
  'missing': 'Missing',
};

class AcceptancePanel extends StatefulWidget {
  const AcceptancePanel({
    super.key,
    required this.request,
    this.pick,
    this.readBytes,
  });
  final Future<String> Function(String, String) request;
  final Future<String?> Function()? pick;
  final Future<List<int>?> Function()? readBytes;
  @override
  State<AcceptancePanel> createState() => _AcceptancePanelState();
}

class _AcceptancePanelState extends State<AcceptancePanel> {
  _Map data = {};
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<List<int>?> _read() async {
    if (widget.readBytes case final reader?) return reader();
    final path = await widget.pick?.call();
    if (path == null || !mounted) return null;
    final file = File(path);
    if (await file.length() > 32768) throw const FormatException();
    return file.openRead(0, 32769).expand((bytes) => bytes).toList();
  }

  Future<void> load({bool importing = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final _Map args = {'action': 'acceptance'};
      if (importing) {
        final bytes = await _read();
        if (bytes == null || !mounted) return;
        if (bytes.length > 32768) throw const FormatException();
        args['action'] = 'importAcceptance';
        args['report'] = jsonDecode(utf8.decode(bytes));
        if (!mounted) return;
        final incoming = args['report'];
        if (data['report'] != null &&
            !(incoming is Map &&
                incoming['schema'] == 'softwarefactory.platform.v1')) {
          final yes = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(context.tr("Replace the last report?")),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(context.tr("Cancel")),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(context.tr("Replacement")),
                ),
              ],
            ),
          );
          if (yes != true || !mounted) return;
        }
      }
      final next = jsonDecode(
        await widget.request('overview', jsonEncode(args)),
      ) as _Map;
      if (next['error'] != null) throw const FormatException();
      if (mounted) setState(() => data = next);
    } catch (_) {
      if (mounted)
        setState(
          () => error = importing
              ? 'Import failed. Choose a valid JSON report up to 32 KiB.'
              : 'Report not available.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = data['report'] as _Map?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr("Local web acceptance"), style: geist(22, weight: 700)),
        const SizedBox(height: 12),
        const SelectableText('dart run tools/web/web_acceptance.dart'),
        Text(
          context.tr(
            "Web and platform reports are visible to admins of this profile.",
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed:
                  busy || (widget.pick == null && widget.readBytes == null)
                  ? null
                  : () => load(importing: true),
              child: Text(context.tr("Import report")),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => load(),
              child: Text(context.tr("Re-test")),
            ),
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          liveMessage(
            context.tr(error!),
            style: TextStyle(color: context.colors.red),
          ),
        SelectableText(
          context.tr("Installed Commit · {0}", [
            data["current"] ?? context.tr("Unknown"),
          ]),
        ),
        if (data['platforms'] case final _Map platforms) _Platforms(platforms),
        if (report == null && !busy)
          Text(context.tr("No report imported yet.")),
        if (report != null) ...[
          const SizedBox(height: 12),
          Text(
            switch (data['match']) {
              'stale' => context.tr("Stale"),
              'unknown' => context.tr("Commit not testable"),
              _ =>
                data['accepted'] == true
                    ? context.tr("Acceptance passed")
                    : context.tr(_states[data['result']] ?? 'Incomplete'),
            },
            style: geist(
              20,
              weight: 700,
              color: data['accepted'] == true ? gold : context.colors.red,
            ),
          ),
          if (report['schema'] != null)
            SelectableText(report['schema'] as String),
          Text('${report["host"]} · ${report["createdAt"]}'),
          SelectableText(report['commit'] ?? context.tr("No commit")),
          if (report['clean'] != true)
            Text(context.tr("No unchanged git status detected.")),
          Text(context.tr("Imported data is not a signed proof of release.")),
          for (final e in _checks.entries)
            row(context.tr(e.value), report['checks'][e.key]),
          const SizedBox(height: 12),
          Text(context.tr("Tool versions"), style: geist(16, weight: 700)),
          for (final e in (report['tools'] as _Map).entries)
            Text('${e.key} · ${e.value ?? context.tr("Missing")}'),
        ],
      ],
    );
  }

  Widget row(String title, _Map entry) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title · ${context.tr(_states[entry["status"]] ?? 'Unknown')} · ${entry["seconds"]} s',
          style: geist(16, weight: 650),
        ),
        Text(entry['reason']),
      ],
    ),
  );
}

class _Platforms extends StatelessWidget {
  const _Platforms(this.data);
  final _Map data;
  @override
  Widget build(BuildContext context) {
    final names = data['labels'] as _Map;
    final pending = (data['pending'] as List)
        .map((key) => names[key])
        .join(' / ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(context.tr("Platform acceptance"), style: geist(19, weight: 700)),
        Text(
          context.tr("Open to the installed commit · {0}", [
            pending.isEmpty ? context.tr("None") : pending,
          ]),
        ),
        Text(
          context.tr(
            "Last measurement run per commit, destination and environment. Information is unsigned. Emulation does not replace hardware testing.",
          ),
        ),
        for (final r in (data['results'] as List).cast<_Map>())
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('${names[r["target"]]} · ${names[r["mode"]]}'),
            subtitle: Text(
              '${r["passed"] != true
                  ? context.tr("Failed")
                  : r["accepted"] == true
                  ? context.tr("Passed")
                  : context.tr("Test run passed")}${r["current"] != true
                  ? context.tr(" · Commit not confirmed")
                  : r["accepted"] != true
                  ? context.tr(" · Open")
                  : ""}\n${r["commit"]}',
            ),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(r["commit"]),
              Text(
                '${r["createdAt"]} · Version ${r["version"]} · ${r["target"] == "windows-amd64" ? "Windows" : "Docker"} ${r["runtime"]}',
              ),
              for (final entry in (r["checks"] as _Map).entries)
                Text(
                  '${names[entry.key]} · ${context.tr(_states[entry.value["status"]] ?? 'Unknown')} · ${entry.value["ms"]} ms',
                ),
            ],
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}
