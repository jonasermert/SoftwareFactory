import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../quality/checks.dart';

typedef _Map = Map<String, dynamic>;

String _message(String? code) => switch (code) {
  'origin' => 'Git origin does not fit any available Flutter project. Check GitHub Sync and origin.',
  'missing' => 'Folder or Git checkout missing. Check drive and path.',
  'manifest' => 'Flutter subfolder, package name or pubspec.yaml Does not fit the catalogue.',
  'git' => 'Install Git and restart the factory.',
  'owner' => 'This folder belongs to another user account, so Git refuses to read it. Give it to the account that runs Software Factory. With Docker this is user 10001.',
  'editor' => 'Editor not found. Check installation folder or PATH.',
  'storage' => 'Stored assignments in checkouts.json check.',
  'limit' => 'Only the first 2.000 The folders were tested. Please select a smaller area.',
  'checking' => 'Before changing the assignment, end the ongoing Flutter test.',
  'busy' => 'A search is already underway.',
  'managed' => 'The server settings define the project folders. Change FACTORY_WEB_CHECKOUTS or remove it to connect folders here.',
  'linked' => 'This project is already connected.',
  'exists' => 'A folder with this name already exists there. Choose another folder or connect the existing one with Scan folders.',
  'access' => 'GitHub does not allow access to this project. Sign in again and check that the GitHub App is installed for this repository.',
  'network' =>
    'GitHub could not be reached. Check the network connection and try again.',
  'space' => 'There is not enough free space for this project.',
  'write' => 'The folder is not writable. Choose another folder.',
  'login' => 'Your session has ended. Sign in and clone the project again.',
  'clone' => 'The project could not be cloned. Try again.',
  'cancelled' => 'Cloning cancelled. No folder was created.',
  'leftover' => 'Cloning stopped, but a hidden folder with partial files could not be removed. Delete it by hand.',
  'packages' => 'The project is connected, but its packages could not be installed. Run flutter pub get in the project folder.',
  _ => 'Working copy could not be checked. Check path and git permissions.',
};

class CheckoutPanel extends StatefulWidget {
  const CheckoutPanel({
    super.key,
    required this.request,
    required this.pick,
    required this.projects,
    this.pickTarget,
    this.onChanged,
    this.web = false,
  });
  final Future<String> Function(String, String) request;
  final Future<String?> Function(BuildContext) pick;

  /// Choose where a cloned project goes. Falls back to [pick].
  final Future<String?> Function(BuildContext)? pickTarget;
  final List<_Map> projects;

  /// Called after a project was connected or disconnected.
  final VoidCallback? onChanged;

  /// Folders belong to the computer that runs the server.
  final bool web;

  @override
  State<CheckoutPanel> createState() => _CheckoutPanelState();
}

class _CheckoutPanelState extends State<CheckoutPanel> {
  Timer? timer;
  List<_Map> rows = [];
  _Map links = {};
  bool busy = false, running = false, scanning = false, cancelled = false;
  bool tools = true, flutter = true, managed = false;
  int count = 0;
  bool known = false;
  _Map? cloning;
  String? error;
  String query = '';

  @override
  void initState() {
    super.initState();
    send('refresh');
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  List<_Map> get missing => [
    for (final row in widget.projects)
      if ('${row['type']}'.startsWith('flutter-') &&
          row['available'] != false &&
          !links.containsKey(row['key']))
        row,
  ]..sort((a, b) => name(a).compareTo(name(b)));

  Future<void> clone() async {
    final row = await showDialog<_Map>(
      context: context,
      builder: (_) => CloneDialog(projects: missing),
    );
    if (row != null && mounted) await send('clone', row: row);
  }

  Future<void> send(String action, {_Map? row, String? editor}) async {
    if (busy) return;
    timer?.cancel();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final key = row?['key'];
      final path = switch (action) {
        'scan' => await widget.pick(context),
        'clone' => await (widget.pickTarget ?? widget.pick)(context),
        _ => row?['path'],
      };
      if (!mounted || (['scan', 'clone'].contains(action) && path == null))
        return;
      if (action == 'link' && links.containsKey(key)) {
        final agreed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(context.tr("Switch checkout?")),
            content: Text(
              context.tr(
                "So far: {0}\n\nNew: {1}\n\nBoth folders remain unchanged.",
                [links[key], path],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.tr("Cancel")),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.tr("Change")),
              ),
            ],
          ),
        );
        if (!mounted || agreed != true) return;
      }
      final data = jsonDecode(
        await widget.request(
          'checkouts',
          jsonEncode({
            'action': action,
            if (key != null) 'key': key,
            if (['scan', 'link', 'clone'].contains(action)) 'path': path,
            if (editor != null) 'editor': editor,
          }),
        ),
      ) as _Map;
      if (!mounted) return;
      if (data['error'] != null) {
        error = _message(data['error']);
        managed = data['error'] == 'managed';
        if (data['error'] == 'busy' && action == 'refresh') {
          running = true;
          timer = Timer(
            const Duration(milliseconds: 500),
            () => send('status'),
          );
        }
        return;
      }
      if (['scan', 'refresh', 'unlink', 'clone'].contains(action)) {
        scanning = action == 'scan';
        cancelled = false;
      }
      if (action == 'cancel') cancelled = cloning == null;
      cloning = data['clone'];
      final before = links.keys.toSet();
      links = data['links'];
      if (known && !setEquals(before, links.keys.toSet()))
        widget.onChanged?.call();
      known = true;
      flutter = data['flutter'] != false;
      tools = flutter && (!widget.web || data['tools'] == true);
      count = data['count'];
      rows = (data['rows'] as List).cast<_Map>();
      running = data['running'];
      if (data['failure'] != null) error = _message(data['failure']);
      if (running)
        timer = Timer(const Duration(milliseconds: 500), () => send('status'));
    } catch (_) {
      running = false;
      error = 'Check local engine and access to profile folder.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String name(_Map row) {
    for (final p in widget.projects) {
      if (p['key'] == row['key'])
        return p['repository'].toString().split('/').last;
    }
    return row['key'] ?? 'No allocation';
  }

  Widget card(_Map row) {
    final linked = row['key'] != null && links[row['key']] == row['path'];
    final valid = row['error'] == null;
    final changes = row['changes'];
    return Container(
      padding: const EdgeInsets.all(18),
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(name(row), style: geist(18, weight: 700)),
              if (valid) ...[
                Text(row['branch'], style: geist(13, mono: true)),
                Text(
                  changes == 0
                      ? context.tr("No changes")
                      : changes == 1
                      ? context.tr("1 Change")
                      : context.tr("{0} Changes", [changes]),
                  style: geist(
                    13,
                    weight: 600,
                    color: changes == 0
                        ? context.colors.green
                        : context.colors.ink,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            row['directory'] ?? row['path'],
            style: geist(13, mono: true, color: context.colors.muted),
          ),
          if (!valid)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.tr(_message(row['error'])),
                style: geist(14, color: context.colors.red),
              ),
            ),
          if (linked || valid) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (linked && tools)
                  FilledButton.icon(
                    icon: const Icon(Icons.terminal, size: 17),
                    label: Text(context.tr("Flutter tests")),
                    onPressed: busy
                        ? null
                        : () => showDialog<void>(
                            context: context,
                            builder: (_) => ChecksDialog(
                              request: widget.request,
                              project: row['key'],
                              name: name(row),
                              directory: valid ? row['directory'] : null,
                              webHost: widget.web,
                            ),
                          ),
                  ),
                if (linked && valid && !widget.web)
                  for (final editor in const {
                    'IntelliJ IDEA': 'idea64.exe',
                    'Cursor': 'Cursor.exe',
                  }.entries)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_new, size: 15),
                      label: Text(editor.key),
                      onPressed: busy
                          ? null
                          : () => send('open', row: row, editor: editor.value),
                    ),
                if (linked)
                  TextButton(
                    onPressed: busy ? null : () => send('unlink', row: row),
                    child: Text(context.tr("Unlink checkout")),
                  )
                else if (valid)
                  FilledButton(
                    onPressed: busy ? null : () => send('link', row: row),
                    child: Text(
                      links.containsKey(row['key'])
                          ? context.tr("Switch checkout")
                          : context.tr("Link checkout"),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ordered = [...rows]
      ..sort((a, b) {
        final valid = (a['error'] == null ? 0 : 1).compareTo(
          b['error'] == null ? 0 : 1,
        );
        return valid != 0 ? valid : name(a).compareTo(name(b));
      });
    final hits = ordered
        .where(
          (r) => '${name(r)} ${r["path"]} ${r["branch"] ?? ""}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    if (managed)
      return Text(
        context.tr(error!),
        style: geist(14, color: context.colors.muted, height: 1.45),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        label(context.tr("Local checkouts  /  {0} connected", [links.length])),
        const SizedBox(height: 10),
        Text(
          context.tr(
            "Choose a repository or project folder. The factory checks Git origin and Flutter package up to two levels deep. Open only trustworthy projects.",
          ),
          style: geist(14, color: context.colors.muted, height: 1.45),
        ),
        if (widget.web) ...[
          const SizedBox(height: 8),
          Text(
            context.tr(
              !flutter
                  ? "The folders are on the server. This Docker image has no Flutter, so checks cannot run here."
                  : tools
                  ? "The folders are on the computer that runs Software Factory."
                  : "The folders are on the computer that runs Software Factory. Flutter checks are off. Restart the server with FACTORY_WEB_TOOLS=1 to run code from connected projects.",
            ),
            style: geist(14, color: context.colors.muted, height: 1.45),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (running) ...[
              Text(switch (cloning) {
                null => context.tr("{0} Repositories tested", [count]),
                {'step': 'packages'} => context.tr(
                  "Installing packages for {0}",
                  [name(cloning!)],
                ),
                _ => context.tr("Cloning {0} · {1}%", [
                  name(cloning!),
                  cloning!['percent'],
                ]),
              }, style: geist(14)),
              OutlinedButton(
                onPressed: busy ? null : () => send('cancel'),
                child: Text(context.tr("Cancel")),
              ),
            ] else ...[
              FilledButton.icon(
                onPressed: busy ? null : () => send('scan'),
                icon: const Icon(Icons.folder_open, size: 18),
                label: Text(context.tr("Scan folders")),
              ),
              if (missing.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: busy ? null : clone,
                  icon: const Icon(Icons.download, size: 18),
                  label: Text(context.tr("Clone project")),
                ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => send('refresh'),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(
                  scanning
                      ? context.tr("Link checkout show")
                      : context.tr("Refresh status"),
                ),
              ),
            ],
            SizedBox(
              width: 280,
              child: TextField(
                onChanged: (value) =>
                    setState(() => query = value.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: context.tr("Project, path or branch"),
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 19),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (running) const LinearProgressIndicator(color: gold),
        if (error != null)
          liveMessage(
            context.tr(error!),
            style: geist(14, color: context.colors.red),
          ),
        if (cancelled)
          Text(
            context.tr(
              "Searches cancelled. The results so far remain visible.",
            ),
          ),
        if (!running && !busy && error == null && hits.isEmpty)
          Text(
            query.isNotEmpty
                ? context.tr("No matching hits.")
                : scanning
                ? context.tr("No Git working copies found.")
                : context.tr("No working copies assigned yet."),
          ),
        if (!running)
          for (final row in hits) card(row),
      ],
    );
  }
}

/// Choose one of the projects that have no folder yet.
class CloneDialog extends StatefulWidget {
  const CloneDialog({super.key, required this.projects});
  final List<_Map> projects;

  @override
  State<CloneDialog> createState() => _CloneDialogState();
}

class _CloneDialogState extends State<CloneDialog> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final hits = [
      for (final row in widget.projects)
        if ('${row['repository']}'.toLowerCase().contains(query)) row,
    ];
    return AlertDialog(
      title: Text(context.tr("Clone project")),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(
                "Choose a project from GitHub. Then select the folder in which its own folder is created.",
              ),
              style: geist(14, color: context.colors.muted, height: 1.45),
            ),
            const SizedBox(height: 8),
            TextField(
              onChanged: (value) =>
                  setState(() => query = value.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: context.tr("Search projects"),
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 19),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: ListView(
                  children: [
                    for (final row in hits)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.download, size: 19),
                        title: Text(row['repository']),
                        onTap: () => Navigator.pop(context, row),
                      ),
                    if (hits.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(context.tr("No matching hits.")),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr("Cancel")),
        ),
      ],
    );
  }
}

/// Browse the folders of the server. A browser cannot share local paths itself.
class FolderDialog extends StatefulWidget {
  const FolderDialog({
    super.key,
    required this.request,
    this.confirm = 'Search this folder',
  });
  final String confirm;
  final Future<String> Function(String, String) request;

  @override
  State<FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<FolderDialog> {
  final input = TextEditingController();
  List<_Map> folders = [];
  String? current, parent, error;
  bool busy = false, more = false;

  @override
  void initState() {
    super.initState();
    load(null);
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> load(String? path) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = jsonDecode(
        await widget.request(
          'checkouts',
          jsonEncode({'action': 'browse', if (path != null) 'path': path}),
        ),
      ) as _Map;
      if (!mounted) return;
      if (data['error'] != null) {
        error = data['error'] == 'missing'
            ? 'This folder does not exist on the server.'
            : _message(data['error']);
        return;
      }
      current = input.text = data['path'];
      parent = data['parent'];
      folders = (data['folders'] as List).cast<_Map>();
      more = data['more'] == true;
    } catch (_) {
      error = 'Folder could not be opened. Check the path and its permissions.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr("Choose project folder")),
    content: SizedBox(
      width: 560,
      height: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: input,
            style: geist(14, mono: true),
            onSubmitted: (value) => load(value.trim()),
            decoration: InputDecoration(
              labelText: context.tr("Folder on the server"),
              suffixIcon: IconButton(
                tooltip: context.tr("Open folder"),
                icon: const Icon(Icons.arrow_forward, size: 19),
                onPressed: busy ? null : () => load(input.text.trim()),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (busy) const LinearProgressIndicator(color: gold),
          if (error != null)
            liveMessage(
              context.tr(error!),
              style: geist(14, color: context.colors.red),
            ),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: ListView(
                key: ValueKey(current),
                children: [
                  if (parent != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.arrow_upward, size: 19),
                      title: Text(context.tr("Parent folder")),
                      onTap: busy ? null : () => load(parent),
                    ),
                  for (final row in folders)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.folder_outlined, size: 19),
                      title: Text(row['name']),
                      onTap: busy ? null : () => load(row['path']),
                    ),
                  if (!busy && current != null && folders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(context.tr("No subfolders.")),
                    ),
                  if (more)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        context.tr(
                          "Only the first 1,000 folders are shown. Enter the path instead.",
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr("Cancel")),
      ),
      FilledButton(
        onPressed: busy || current == null
            ? null
            : () => Navigator.pop(context, current),
        child: Text(context.tr(widget.confirm)),
      ),
    ],
  );
}
