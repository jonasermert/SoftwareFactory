import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import 'diagnostics.dart';
import 'repair.dart';

typedef _Map = Map<String, dynamic>;
const _states = {
  'running': 'Running',
  'cancelled': 'Cancelled',
  'passed': 'Passed',
  'failed': 'Failed',
  'error': 'Process errors',
  'timeout': 'Time limit reached',
};
const _commands = {
  'analyze': 'flutter analyze --no-pub',
  'test': 'flutter test --no-pub --reporter expanded',
  'coverage': 'flutter test --no-pub --coverage --reporter expanded',
  "outdated": "flutter pub outdated --json",
};

String _error(String? code) => switch (code) {
  'sdk' =>
    'Flutter missing in the PATH. Set up the SDK and restart the factory.',
  'image' => 'This Docker image has no Flutter and cannot run checks. If you trust your projects, add compose/compose.flutter.yaml when you start Docker Compose. Flutter then runs in its own container.',
  'origin' ||
  'manifest' ||
  'missing' ||
  'changed' => 'The assignment has changed. Re-check of the checkout.',
  'busy' => 'There is already an check.',
  'storage' => 'The local course is not available. Check profile folders.',
  'unsupported' => 'No preview is available for this file.',
  'editor' =>
    'The editor could not be started. Checking installation installation.',
  'invalid' => 'Diagnosis no longer available. Update the history.',
  'git' => 'Git is missing in the PATH.',
  _ => 'The local engine could not complete the request.',
};

String _commit(_Map row) {
  final id = row['commit'] as String;
  return id == '(initial)' ? 'Without committing' : id.substring(0, 8);
}

String _time(_Map row) =>
    DateTime.parse(row['started']).toLocal().toString().substring(0, 16);

class ChecksDialog extends StatefulWidget {
  const ChecksDialog({
    super.key,
    this.webHost = false,
    required this.project,
    required this.name,
    required this.directory,
    required this.request,
  });
  final String project, name;
  final bool webHost;
  final String? directory;
  final Future<String> Function(String, String) request;
  @override
  State<ChecksDialog> createState() => _ChecksDialogState();
}

class _ChecksDialogState extends State<ChecksDialog> {
  Timer? timer;
  final scroll = ScrollController();
  List<_Map> history = [];
  _Map? active, unsaved, diagnosis, undo;
  String? notice;
  String? selected, error, other, startIssue;
  String historyOutput = '', query = '';
  bool statusKnown = false;
  bool get canStart => statusKnown && startIssue == null;
  bool loading = true, pending = false, cancelling = false, follow = true;
  @override
  void initState() {
    super.initState();
    send('status');
  }

  @override
  void dispose() {
    timer?.cancel();
    scroll.dispose();
    super.dispose();
  }

  Future<void> repair({int? index, int? point, bool revert = false}) async {
    if (pending) return;
    timer?.cancel();
    setState(() {
      pending = true;
      error = null;
      notice = null;
    });
    final args = {
      'key': widget.project,
      'directory': widget.directory,
      if (!revert) ...{
        'selected': diagnosis!['id'],
        'index': index,
        'point': point,
      },
    };
    Future<_Map> request(String action, [String? token]) async {
      final result = jsonDecode(
        await widget.request(
          'checks',
          jsonEncode({
            ...args,
            'action': action,
            if (token != null) 'token': token,
          }),
        ),
      ) as _Map;
      if (result['error'] != null) throw _error(result['error']);
      return result;
    }

    String? message;
    try {
      String? token;
      if (revert) {
        token = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(context.tr("Replacement?")),
            content: Text(
              context.tr("{0} · Line {1} is reset to the pre-repair stand.", [
                undo!["file"],
                undo!["line"],
              ]),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.tr("Cancel")),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, undo!['id']),
                child: Text(context.tr("Reset")),
              ),
            ],
          ),
        );
      } else {
        final data = await request('repairPreview');
        if (!mounted) return;
        token = await showDialog<String>(
          context: context,
          builder: (_) => RepairPreview(data: data),
        );
      }
      if (token == null || !mounted) return;
      final result = await request(
        revert ? 'repairUndo' : 'repairApply',
        token,
      );
      if (!mounted) return;
      message = revert
          ? 'Reset repairs.'
          : result['started'] == true
          ? 'Repairs undertaken. Test started.'
          : 'Repairs undertaken. Please start the test manually.';
    } catch (e) {
      error = e is String
          ? e
          : 'Action not confirmed. Please check checkout and history.';
    } finally {
      if (mounted) setState(() => pending = false);
    }
    if (message != null && mounted) {
      await send('status');
      if (mounted) setState(() => notice = message);
    }
  }

  Future<void> send(
    String action, {
    String? mode,
    String? id,
    int? index,
    String? editor,
    int? point,
  }) async {
    if (pending) return;
    timer?.cancel();
    setState(() {
      pending = true;
      error = null;
      notice = null;
      if (action == 'cancel') cancelling = true;
    });
    try {
      final result = jsonDecode(
        await widget.request(
          'checks',
          jsonEncode({
            'action': action,
            'key': widget.project,
            if (action == 'start') ...{
              'mode': mode,
              'directory': widget.directory,
            },
            if (action == 'cancel') 'id': active?['id'],
            if (index != null) ...{
              'selected': diagnosis!['id'],
              'index': index,
              'directory': widget.directory,
              if (editor != null) 'editor': editor,
              if (point != null) 'point': point,
            } else if (id != null)
              'selected': id,
          }),
        ),
      ) as _Map;
      if (!mounted) return;
      if (result['error'] != null) {
        if (action == 'cancel') cancelling = false;
        statusKnown = false;
        error = _error(result['error']);
        if (!result.containsKey('active')) return;
      }
      if (result['error'] == null && (action == 'task' || action == 'source')) {
        notice = action == 'task'
            ? context.tr("Task #{0} created.", [result["task"]])
            : 'Editor launch requested.';
        return;
      }
      // Storage errors may still carry live cancellation state. Keep the
      // last readable history separate from a running command's output.
      final nextActive = result['active'] as _Map?;
      final nextUnsaved = result['unsaved'] as _Map?;
      final nextBusy = result['busy'] as String?;
      if (result['error'] == null) {
        final rows = List<_Map>.from(result['history'] as List);
        final previous = result['output'] as String? ?? '';
        final issue = result['startIssue'] as String?;
        final report = result['diagnosis'] as _Map?;
        if (action == 'status') undo = result['undo'];
        startIssue = issue;
        diagnosis = report;
        history = rows;
        selected = id;
        historyOutput = previous;
        statusKnown = true;
      } else {
        diagnosis = null;
        undo = null;
      }
      final wasActive = active != null;
      active = nextActive;
      unsaved = nextUnsaved;
      other = active == null ? nextBusy : null;
      if (active == null) cancelling = false;
      if (action == 'start' || action == 'rerun') follow = true;
      if (active != null || other != null) {
        timer = Timer(
          const Duration(milliseconds: 650),
          () => send('status', id: selected),
        );
      }
      if ((active != null || wasActive) && follow ||
          (id != null && other == null)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && scroll.hasClients)
            scroll.jumpTo(id != null ? 0 : scroll.position.maxScrollExtent);
        });
      }
    } catch (_) {
      statusKnown = false;
      error = _error(null);
      cancelling = false;
    } finally {
      if (mounted)
        setState(() {
          loading = false;
          pending = false;
        });
    }
  }

  // The checks API can return console output without a history entry.
  // Show only the text in that case, without inferring a command or result.
  Widget console(String text, {_Map? row}) => Container(
    decoration: BoxDecoration(
      color: context.colors.ink,
      borderRadius: smallRadius,
    ),
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (row != null) ...[
          copyableText(
            '\$ ${_commands[row["mode"]]}',
            style: geist(13, mono: true, color: gold, weight: 600),
          ),
          const SizedBox(height: 10),
          if (row['coverage'] != null)
            Text(
              context.tr("Line cover · {0} %", [row["coverage"]["percent"]]),
              style: geist(14, color: gold),
            ),
          if (row['truncated'] == true)
            Text(
              context.tr("… Start cut short"),
              style: geist(12, color: gold),
            ),
        ],
        SizedBox(
          height: 165,
          child: Scrollbar(
            controller: scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.only(right: 14),
              child: copyableText(
                text.isEmpty
                    ? (row?['status'] == 'running'
                          ? context.tr("Wait for the output …")
                          : context.tr("No console output."))
                    : text,
                style: geist(
                  13,
                  mono: true,
                  color: context.colors.paper,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget log(_Map row, String text) {
    final status = row['status'];
    final color = switch (status) {
      'passed' => context.colors.green,
      'failed' || 'error' || 'timeout' => context.colors.red,
      _ => context.colors.ink,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              context.tr(_states[status] ?? 'Unknown'),
              style: geist(15, weight: 700, color: color),
            ),
            Text('${row["seconds"]} s', style: geist(13, mono: true)),
            if (row['code'] != null)
              Text(
                context.tr("Exit {0}", [row["code"]]),
                style: geist(13, mono: true),
              ),
            Text(
              '${row["branch"]} · ${_commit(row)}',
              style: geist(13, mono: true),
            ),
            if (row["trigger"] == "repair")
              Text(
                context.tr("After repair"),
                style: geist(13, color: context.colors.muted),
              ),
            if (row["trigger"] == "commit" || row["trigger"] == "timer")
              Text(
                row["trigger"] == "commit"
                    ? context.tr("New Commitment")
                    : context.tr("Schedule"),
                style: geist(13, color: context.colors.muted),
              ),
            if (row['changes'] != 0)
              Text(
                context.tr("With local changes"),
                style: geist(13, color: context.colors.muted),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (row['target'] != null)
          Text(
            context.tr("Single test · {0} · {1}", [
              row["target"]["name"],
              row["target"]["file"],
            ]),
            style: geist(14, weight: 600),
          ),
        if (diagnosis?['id'] == row['id'] && diagnosis != null)
          Diagnostics(
            key: ValueKey(row['id']),
            data: diagnosis!,
            canRerun: canStart,
            blocked:
                pending ||
                other != null ||
                widget.directory != row['directory'],
            onCompare: (id) => send('status', id: id),
            onAction: (action, index, {editor, point}) async {
              if (action == 'repairPreview') {
                await repair(index: index, point: point);
                return;
              }
              if (action == 'task') {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(context.tr("Create task?")),
                    content: Text(
                      context.tr(
                        "On the Board of {0} see category, note, commit and relative source points for project members.",
                        [widget.name],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(context.tr("Cancel")),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(context.tr("Create")),
                      ),
                    ],
                  ),
                );
                if (!mounted || confirmed != true) return;
              }
              await send(action, index: index, editor: editor, point: point);
            },
          ),
        if (status == 'running') const LinearProgressIndicator(color: gold),
        console(text, row: row),
        if (status == 'running')
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => follow = !follow),
              child: Text(
                follow
                    ? context.tr("Breaking the scrolls")
                    : context.tr("Issued following"),
              ),
            ),
          ),
        if (status == 'error')
          Text(
            context.tr(
              "Flutter process could not be executed. Check SDK and permissions.",
            ),
            style: geist(14, color: context.colors.red),
          ),
        const SizedBox(height: 6),
        copyableText(
          '${_time(row)} · ${row["directory"]}\n${row["commit"]}',
          style: geist(
            12,
            color: context.colors.muted,
            mono: true,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final running = active != null;
    final blocked =
        pending ||
        loading ||
        running ||
        other != null ||
        widget.directory == null;
    final row =
        active ??
        (selected == null ? unsaved : null) ??
        history
            .where((r) => selected == null || r['id'] == selected)
            .firstOrNull;
    final hits = history
        .where(
          (r) => '${r["commit"]} ${r["branch"]} ${r["mode"]}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    return Dialog(
      backgroundColor: context.colors.panel,
      shape: const RoundedRectangleBorder(borderRadius: smallRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 775),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label(
                          widget.webHost
                              ? context.tr("Flutter  /  Dashboard-Rechner")
                              : context.tr("Flutter / Local Exams"),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.name,
                          style: geist(24, weight: 700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr("Close"),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.directory != null) ...[
                        copyableText(
                          widget.directory!,
                          style: geist(13, mono: true),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.tr(
                            "Start only trustworthy projects. Tests run local code. Dependencies must already be installed. „Checking packages” requests the package register. „Test Coverage writes coverage/lcov.info.",
                          ),
                          style: geist(
                            13,
                            color: context.colors.muted,
                            height: 1.4,
                          ),
                        ),
                      ] else
                        Text(
                          context.tr(
                            "Checkout not available. You can still read the history.",
                          ),
                        ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          for (final mode in _commands.keys)
                            Tooltip(
                              message: _commands[mode],
                              child: FilledButton.icon(
                                onPressed: blocked || !canStart
                                    ? null
                                    : () => send('start', mode: mode),
                                icon: const Icon(Icons.play_arrow, size: 18),
                                label: Text(
                                  mode == "outdated"
                                      ? context.tr("Checking packages")
                                      : mode == 'coverage'
                                      ? context.tr("Test coverage")
                                      : "flutter $mode",
                                ),
                              ),
                            ),
                          if (undo != null &&
                              widget.directory == undo!['directory'])
                            OutlinedButton.icon(
                              onPressed: blocked
                                  ? null
                                  : () => repair(revert: true),
                              icon: const Icon(Icons.undo, size: 18),
                              label: Text(context.tr("Repair reversed")),
                            ),
                          if (running)
                            OutlinedButton.icon(
                              onPressed: pending || cancelling
                                  ? null
                                  : () => send('cancel'),
                              icon: const Icon(Icons.stop, size: 17),
                              label: Text(
                                cancelling
                                    ? context.tr("Is terminated …")
                                    : context.tr("Cancel"),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (running)
                        Text(
                          context.tr(
                            "When this dialogue is concluded, the check shall continue.",
                          ),
                          style: geist(13, color: context.colors.muted),
                        ),
                      if (other != null)
                        Text(
                          context.tr(
                            "Test for {0} running. Open the Flutter Exams there to break off.",
                            [other],
                          ),
                        ),
                      if (notice != null)
                        Text(
                          context.tr(notice!),
                          style: geist(14, color: context.colors.green),
                        ),
                      if (error != null ||
                          startIssue != null ||
                          (!statusKnown && !loading && !pending))
                        Row(
                          children: [
                            Expanded(
                              child: liveMessage(
                                context.tr(error ?? _error(startIssue)),
                                urgent: true,
                                style: geist(14, color: context.colors.red),
                              ),
                            ),
                            TextButton(
                              onPressed: pending
                                  ? null
                                  : () => send('status', id: selected),
                              child: Text(context.tr("Refresh")),
                            ),
                          ],
                        ),
                      if (unsaved != null)
                        Text(
                          context.tr(
                            "History could not be stored. Checking for storage space.",
                          ),
                          style: geist(14, color: context.colors.red),
                        ),
                      if (loading) const LinearProgressIndicator(color: gold),
                      if (row != null)
                        log(
                          row,
                          identical(row, unsaved) || identical(row, active)
                              ? row['output'] ?? ''
                              : historyOutput,
                        )
                      else if (historyOutput.isNotEmpty && selected == null)
                        console(historyOutput),
                      const SizedBox(height: 16),
                      label(
                        context.tr("History  /  {0} of 50", [history.length]),
                      ),
                      if (history.isEmpty && !loading)
                        Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Text(context.tr("No completed check.")),
                        ),
                      if (history.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        TextField(
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: context.tr("Commit, Branch or Command"),
                            prefixIcon: Icon(Icons.search, size: 18),
                          ),
                          onChanged: (s) =>
                              setState(() => query = s.trim().toLowerCase()),
                        ),
                        if (hits.isEmpty)
                          Text(context.tr("No suitable tests.")),
                        for (final item in hits)
                          ListTile(
                            enabled: !pending && !running,
                            selected: item['id'] == row?['id'],
                            selectedTileColor: context.colors.mist,
                            leading: Icon(
                              item['status'] == 'passed'
                                  ? Icons.check_circle_outline
                                  : Icons.info_outline,
                              color: item['status'] == 'passed'
                                  ? context.colors.green
                                  : context.colors.muted,
                            ),
                            title: Text(
                              '${item["target"] == null ? "flutter" : context.tr("Single test")} ${item["mode"] == "outdated"
                                  ? "pub outdated"
                                  : item["mode"] == "coverage"
                                  ? "test --coverage"
                                  : item["mode"]} · ${context.tr(_states[item["status"]] ?? "Unknown")}',
                              style: geist(14, weight: 600),
                            ),
                            subtitle: Text(
                              '${_time(item)} · ${_commit(item)} · ${item["seconds"]} s',
                              style: geist(
                                12,
                                mono: true,
                                color: context.colors.muted,
                              ),
                            ),
                            onTap: () => send('status', id: item['id']),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
