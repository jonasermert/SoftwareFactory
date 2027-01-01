import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:factory_dashboard/setup/backup_inventory.dart';
import '../appearance/design.dart';

class DesktopFiles {
  const DesktopFiles({
    required this.pickDatabase,
    this.pickCheckout,
    this.pickReport,
    required this.pickDirectory,
    required this.selectDirectory,
  });
  final Future<String?> Function() pickDatabase;
  final Future<String?> Function()? pickCheckout;
  final Future<String?> Function()? pickReport;
  final Future<String?> Function()? pickDirectory;
  final Future<void> Function(String) selectDirectory;
}

class StoragePanel extends StatefulWidget {
  const StoragePanel({
    super.key,
    required this.request,
    required this.files,
    required this.restarts,
  });
  final Future<String> Function(String, String) request;
  final DesktopFiles files;
  final int restarts;
  @override
  State<StoragePanel> createState() => _StoragePanelState();
}

String _size(int bytes) => bytes < 1048576
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / 1048576).toStringAsFixed(1)} MB';

class _StoragePanelState extends State<StoragePanel> {
  Map<String, dynamic>? data;
  String? error, created;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    perform('status');
  }

  void acceptInventory(Map<String, dynamic> result, {required bool backup}) {
    bool count(Object? value) => value is int && value >= 0;
    if (result['folder'] is! String ||
        (result['folder'] as String).isEmpty ||
        result['sqlite'] is! String ||
        !count(result['schema']) ||
        !count(result['size']) ||
        !count(result['tasks']) ||
        result['integrity'] is! bool ||
        result['warning'] is! bool) {
      throw const FormatException();
    }
    final entries = (result['backups'] as List).cast<Map<String, dynamic>>();
    final names = <String>{};
    for (final entry in entries) {
      recordBackupName(entry['file'], names);
      if (!count(entry['size'])) {
        throw const FormatException();
      }
    }
    if (backup) {
      // Both engines return the complete inventory without a creation ID.
      // An unchanged or ambiguous list cannot confirm this particular backup.
      if (data?['folder'] != result['folder']) throw const FormatException();
      final previous = (data!['backups'] as List)
          .map((row) => row['file'])
          .toSet();
      final added = entries
          .where(
            (row) =>
                (row['file'] as String).startsWith('manual-') &&
                !previous.contains(row['file']),
          )
          .single;
      if (added['size'] == 0) throw const FormatException();
      created = added['file'];
    }
    data = result;
  }

  Future<void> perform(String action, [String? file]) async {
    if (busy) return;
    setState(() {
      busy = true;
      created = null;
      error = null;
    });
    try {
      if (action == 'import' || action == 'directory') {
        file = await (action == 'import'
            ? widget.files.pickDatabase
            : widget.files.pickDirectory!)();
        if (!mounted || file == null) return;
      }
      if (file != null) {
        final folder = action == 'directory';
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              folder
                  ? context.tr("Change data folders?")
                  : context.tr("Replace current data?"),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(file!, style: geist(13, mono: true)),
                  const SizedBox(height: 14),
                  Text(
                    folder
                        ? context.tr(
                            "This folder opens as your own profile. The previous data stays at their place. In the empty folder you set up a new account.",
                          )
                        : context.tr(
                            "The engine saves a safety copy first. Restoring replaces accounts, tasks and pilot data, clears the queue and run history, and signs you out. You will need the password from the backup.",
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
                child: Text(
                  folder
                      ? context.tr("Change the folder")
                      : context.tr("Replacement of data"),
                ),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        if (folder) {
          await widget.files.selectDirectory(file);
          return;
        }
      }
      final result = jsonDecode(
        await widget.request(
          'storage',
          jsonEncode({
            'action': action,
            if (file != null) ...{'file': file, 'confirm': true},
          }),
        ),
      ) as Map<String, dynamic>;
      if (result['error'] != null) throw const FormatException();
      if (action == 'restore' || action == 'import') {
        if (result['signedOut'] != true) throw const FormatException();
        return;
      }
      acceptInventory(result, backup: action == 'backup');
    } catch (_) {
      if (action == 'status' || action == 'backup') data = null;
      error = switch (action) {
        'import' || 'restore' => 'Restoration not confirmed. Check file, version and current data status.',
        'directory' => 'Data folder could not be opened.',
        'backup' => 'Backup not confirmed. Refresh the list and check disk space and write permissions.',
        _ => 'Database status not available.',
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = data;
    final entries = (info?['backups'] as List? ?? [])
        .cast<Map<String, dynamic>>();
    return AlertDialog(
      backgroundColor: context.colors.panel,
      shape: const RoundedRectangleBorder(borderRadius: smallRadius),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label('Software Factory  /  Windows'),
          const SizedBox(height: 8),
          Text(
            context.tr("Data & backups"),
            style: geist(27, weight: 700, spacing: -1),
          ),
        ],
      ),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (busy && info == null)
                const LinearProgressIndicator(color: gold),
              if (info != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.colors.mist,
                    borderRadius: smallRadius,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info['integrity'] == true
                            ? context.tr("Engine connected · Database checked")
                            : context.tr("Database verification failed"),
                        style: geist(
                          15,
                          weight: 600,
                          color: info['integrity'] == true
                              ? context.colors.green
                              : context.colors.red,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.tr(
                          "SQLite {0} · Schema {1} · {2} · {3} Tasks · Restarts {4}",
                          [
                            info['sqlite'],
                            info['schema'],
                            _size(info['size']),
                            info['tasks'],
                            widget.restarts,
                          ],
                        ),
                        style: geist(13, color: context.colors.muted),
                      ),
                      const SizedBox(height: 10),
                      SelectableText(
                        info['folder'],
                        style: geist(13, mono: true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : () => perform('backup'),
                      icon: const Icon(Icons.backup_outlined, size: 18),
                      label: Text(context.tr("Secure now")),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : () => perform('import'),
                      child: Text(context.tr("Import SQLite")),
                    ),
                    if (widget.files.pickDirectory != null)
                      OutlinedButton(
                        onPressed: busy ? null : () => perform('directory'),
                        child: Text(context.tr("Change the folder")),
                      ),
                  ],
                ),
                if (info['warning'] == true)
                  Text(
                    context.tr("Automatic backup failed."),
                    style: geist(14, color: context.colors.red),
                  ),
              ],
              if (error != null)
                liveMessage(
                  context.tr(error!),
                  urgent: true,
                  style: geist(14, color: context.colors.red),
                ),
              if (created != null)
                liveMessage(
                  context.tr("Backup created · {0}", [created]),
                  style: geist(14, color: context.colors.green),
                ),
              if (info != null) ...[
                const SizedBox(height: 20),
                label('Backups  /  ${entries.length}'),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    "When first loading per day, a backup is created. The last seven day backups are preserved. Manual safeguards remain.",
                  ),
                  style: geist(13, color: context.colors.muted, height: 1.45),
                ),
                const SizedBox(height: 8),
                for (final row in entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.storage_outlined),
                    title: Text(row['file'], style: geist(13, mono: true)),
                    subtitle: Text(_size(row['size'])),
                    trailing: IconButton(
                      tooltip: context.tr("Recovery"),
                      onPressed: busy || row['size'] == 0
                          ? null
                          : () => perform('restore', row['file']),
                      icon: const Icon(Icons.restore),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => perform('status'),
          child: Text(context.tr("Refresh")),
        ),
        FilledButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(context.tr("Finished")),
        ),
      ],
    );
  }
}
