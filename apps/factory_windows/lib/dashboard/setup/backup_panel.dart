import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:factory_dashboard/setup/backup_inventory.dart';

import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;

class BackupPanel extends StatefulWidget {
  const BackupPanel({super.key, required this.request});
  final Future<String> Function(String, String) request;
  @override
  State<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends State<BackupPanel> {
  bool busy = false;
  String? error;
  List<_Map> backups = [];
  _Map? report, selected;
  String? created;

  @override
  void initState() {
    super.initState();
    run('backups');
  }

  Future<void> run(String action) async {
    if (busy) return;
    final item = selected;
    setState(() {
      busy = true;
      report = null;
      selected = null;
      created = null;
      error = null;
    });
    try {
      final data = jsonDecode(
        await widget.request(
          'overview',
          jsonEncode({
            'action': action,
            if (action == 'probeBackup') ...{
              'file': item!['file'],
              'sha256': item['sha256'],
            },
          }),
        ),
      ) as _Map;
      if (!mounted) return;
      if (data['error'] != null) throw const FormatException();
      final entries = List<_Map>.from(data['backups'] as List);
      final names = <String>{};
      for (final entry in entries) {
        recordBackupName(entry['file'], names);
        final stamp = entry['at'];
        final digest = entry['sha256'];
        if (entry['eligible'] is! bool ||
            stamp != null && DateTime.tryParse(stamp) == null ||
            entry['eligible'] == true &&
                (digest is! String ||
                    !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest))) {
          throw const FormatException();
        }
      }
      final trial = action == 'probeBackup' ? data['report'] : null;
      if (action == 'probeBackup' &&
          (trial is! _Map ||
              trial['file'] != item!['file'] ||
              trial['sha256'] != item['sha256'] ||
              trial['tasks'] is! int ||
              trial['tasks'] < 0 ||
              trial['comments'] is! int ||
              trial['comments'] < 0 ||
              trial['pilot'] is! List ||
              !(trial['pilot'] as List).every(
                const {'pilot_state', 'pilot_decisions'}.contains,
              ))) {
        throw const FormatException();
      }
      final name = action == 'createBackup' ? data['created'] as String : null;
      if (name != null) {
        final added = entries.singleWhere((entry) => entry['file'] == name);
        if (!name.startsWith('manual-') ||
            backups.any((entry) => entry['file'] == name) ||
            added['eligible'] != true ||
            added['legacy'] != false ||
            added['schema'] != 1 ||
            added['size'] is! int ||
            added['size'] <= 0 ||
            added['at'] == null) {
          throw const FormatException();
        }
      }
      setState(() {
        backups = entries;
        report = trial;
        created = name;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => error = switch (action) {
            'probeBackup' =>
              'Trial rejected. Check the checksum, schema and contents.',
            'createBackup' => 'Backup not confirmed. Refresh the list and check disk space and write permissions.',
            _ =>
              'Backups not available. Check storage space and access rights.',
          },
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = report;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr("Board backups"), style: geist(21, weight: 700)),
        Text(
          context.tr(
            "The sample uses a temporary profile. The active board remains unchanged.",
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: busy ? null : () => run('createBackup'),
              child: Text(context.tr("Creating a secure")),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => run('backups'),
              child: Text(context.tr("Update list")),
            ),
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          liveMessage(
            context.tr(error!),
            urgent: true,
            style: TextStyle(color: context.colors.red),
          ),
        if (created != null)
          liveMessage(context.tr("Backup created · {0}", [created])),
        if (result != null) ...[
          liveMessage(
            context.tr("Trial passed"),
            style: geist(17, weight: 650),
          ),
          Text('${result["file"]} · SHA-256 ${result["sha256"]}'),
          Text(
            context.tr(
              "{0} Tasks · {1} Comments · History, accounts, roles and audit log",
              [result["tasks"], result["comments"]],
            ),
          ),
          Text(
            context.tr("Pilot data · {0}", [
              (result["pilot"] as List).isEmpty
                  ? context.tr("no tables included")
                  : result["pilot"].join(", "),
            ]),
          ),
          Text(
            context.tr(
              "Omitted on import · Sessions, login errors, working copies, external keys and run reports",
            ),
          ),
        ],
        if (!busy && backups.isEmpty && error == null)
          Text(context.tr("There are no backups yet.")),
        for (final b in backups) ...[
          const Divider(),
          Text(b['file'], style: geist(15, weight: 650)),
          if (b['at'] != null)
            Text(
              context.tr("File status · {0} · Schema {1} · {2} Bytes", [
                DateTime.parse(b["at"]).toLocal(),
                b["schema"] ?? "unknown",
                b["size"],
              ]),
            ),
          if (b['sha256'] != null) copyableText('SHA-256 ${b["sha256"]}'),
          if (b['legacy'] == true)
            Text(
              context.tr("No stored checksum. Compare with a trusted copy."),
            ),
          if (b['eligible'] != true)
            Text(context.tr("Locked · File, scheme or checksum incorrect"))
          else if (selected == b)
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => setState(() => selected = null),
                  child: Text(context.tr("Cancel")),
                ),
                FilledButton(
                  onPressed: () => run('probeBackup'),
                  child: Text(context.tr("Starting the sample")),
                ),
              ],
            )
          else
            OutlinedButton(
              onPressed: busy ? null : () => setState(() => selected = b),
              child: Text(context.tr("Prepare trial")),
            ),
        ],
      ],
    );
  }
}
