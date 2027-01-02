import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show LogicalKeyboardKey, KeyDownEvent;

import '../appearance/design.dart';

typedef _Job = Map<String, dynamic>;
const _orange = Color(0xffff862e);
const _states = {
  'running': 'Running',
  'cancelled': 'Cancelled',
  'passed': 'Successful',
  'failed': 'Error',
  'preview': 'Preview',
  'applied': 'Taken over',
  'timeout': 'Time limit',
};

class ProjectTerminal extends StatefulWidget {
  const ProjectTerminal({super.key, required this.request, this.initial});
  final Future<String> Function(String, String) request;
  final String? initial;

  @override
  State<ProjectTerminal> createState() => _ProjectTerminalState();
}

class _ProjectTerminalState extends State<ProjectTerminal> {
  final input = TextEditingController(text: 'cli info');
  final screen = ScrollController();
  final focus = FocusNode();
  late String project = widget.initial ?? '';
  List<String> projects = [], commands = [];
  List<_Job> jobs = [], receipts = [];
  String? error;
  _Job? readiness;
  String? version;
  int observed = 0;
  int cursor = 0;
  bool configured = false, busy = false;
  Timer? timer;
  bool polling = false;
  String? cancelAfterPoll;
  _Job? get last => jobs.isEmpty ? null : jobs.last;
  bool get running => last?['state'] == 'running';

  @override
  void initState() {
    super.initState();
    send('list');
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    screen.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<_Job> request(String op) async {
    final raw = await widget.request(
      'overview',
      jsonEncode({
        'action': 'cli',
        'op': op,
        'project': project,
        if (op == 'start') 'command': input.text,
        if (op != 'list' && op != 'start') 'id': last?['id'],
      }),
    );
    return jsonDecode(raw) as _Job;
  }

  Future<void> send(String op) async {
    if (busy) {
      // A slow poll must not swallow a click or race a second mutation.
      if (op == 'cancel' && polling && running && cancelAfterPoll == null) {
        setState(() => cancelAfterPoll = last!['id'] as String);
      }
      return;
    }
    timer?.cancel();
    setState(() {
      busy = true;
      polling = op == 'poll';
      error = null;
      if (op == 'list') {
        jobs = [];
        receipts = [];
        commands = [];
        cursor = 0;
        observed = 0;
        readiness = null;
        configured = false;
        version = null;
      }
    });
    try {
      var row = await request(op);
      if (!mounted) return;
      if (row['error'] != null) {
        error = row['error'].toString();
        return;
      }
      if (op == 'list') {
        projects = (row['projects'] as List).cast<String>();
        if (projects.isNotEmpty && !projects.contains(project)) {
          project = projects.first;
          row = await request('list');
          if (!mounted) return;
        }
        receipts = List<_Job>.from((row['receipts'] as List?) ?? const []);
        readiness = row['readiness'] as _Job?;
        version = row["cliVersion"] as String?;
        observed = (row["observed"] as List?)?.length ?? 0;
        configured = row['configured'] == true;
        commands = (row['commands'] as List).cast<String>();
        jobs = List<_Job>.from(row['jobs'] as List);
      } else {
        if (row['project'] != project) throw StateError('Project changed');
        jobs.removeWhere((j) => j['id'] == row['id']);
        jobs.add(row);
        if (jobs.length > 10) jobs.removeAt(0);
        if (op == 'start') input.clear();
      }
      cursor = jobs.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && screen.hasClients)
          screen.jumpTo(screen.position.maxScrollExtent);
      });
    } catch (_) {
      jobs = [];
      readiness = null;
      configured = false;
      error = 'Check and reload the session or connection.';
    } finally {
      if (mounted) {
        final queued = cancelAfterPoll;
        setState(() {
          busy = false;
          polling = false;
          cancelAfterPoll = null;
        });
        if (running &&
            queued != null &&
            queued == last?['id'] &&
            last?['project'] == project &&
            error == null) {
          unawaited(send('cancel'));
        } else if (running) {
          timer = Timer(const Duration(milliseconds: 600), () => send('poll'));
        }
      }
    }
  }

  void suggest(String value) {
    input.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final status = readiness;
    final ready =
        configured &&
        projects.contains(project) &&
        !busy &&
        status?['ready'] == true;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 940,
        height: 680,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.terminal, color: _orange),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      kIsWeb ? 'project CLI · Web' : 'project CLI · Windows',
                      style: geist(18, weight: 650),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr("Reload"),
                    onPressed: busy || running ? null : () => send('list'),
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: context.tr("Close"),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (projects.isNotEmpty)
                DropdownButton<String>(
                  isExpanded: true,
                  value: projects.contains(project) ? project : null,
                  items: [
                    for (final p in projects)
                      DropdownMenuItem(value: p, child: Text(p)),
                  ],
                  onChanged: busy || running
                      ? null
                      : (v) {
                          if (v == null) return;
                          project = v;
                          input.text = 'cli info';
                          send('list');
                        },
                ),
              if (status != null && projects.contains(project))
                Semantics(
                  container: true,
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      Text(
                        status['ready'] == true
                            ? context.tr("Start-up ready")
                            : context.tr("Start locked"),
                        style: geist(14, weight: 650),
                      ),
                      Text(
                        configured
                            ? context.tr("CLI · found")
                            : context.tr("CLI · missing"),
                      ),
                      if (version != null)
                        Text(
                          context.tr("v{0} · {1} Orders confirmed", [
                            version,
                            observed,
                          ]),
                        ),
                      if (status["package"] != null)
                        Text(context.tr("Package · {0}", [status['package']])),
                      Text(
                        status['verified'] == true
                            ? 'Git · ${(status["commit"] as String).substring(0, 10)}'
                            : status['reason'] as String,
                      ),
                      Text(
                        status['write'] == true
                            ? context.tr("Generators · enabled")
                            : context.tr("Generators · Preview only"),
                      ),
                      Text(
                        status['checks'] == true
                            ? context.tr("Check runs · enabled")
                            : context.tr("Check runs · locked"),
                      ),
                    ],
                  ),
                ),
              if (!busy && !configured)
                Text(
                  kIsWeb
                      ? context.tr(
                          "Configure FACTORY_CLI on the server and restart it.",
                        )
                      : context.tr(
                          "FACTORY_CLI on cli.exe Set and restart the app.",
                        ),
                ),
              if (!busy && projects.isEmpty)
                Text(
                  kIsWeb
                      ? context.tr("No server checkout is linked.")
                      : context.tr("Under Projects, Link a Working Copy."),
                ),
              if (error != null)
                liveMessage(
                  context.tr(error!),
                  style: geist(14, color: context.colors.red),
                ),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: Color(0xff101011),
                    borderRadius: smallRadius,
                  ),
                  padding: const EdgeInsets.all(14),
                  child: ListView(
                    controller: screen,
                    children: [
                      for (final receipt in receipts.where(
                        (r) => r['project'] == project,
                      ))
                        Text(
                          context.tr("Process · {0} UTC · {1} · Exit {2}", [
                            receipt['at'],
                            receipt['state'],
                            receipt['code'] ?? '–',
                          ]),
                          style: geist(
                            12,
                            color: context.colors.mist,
                            mono: true,
                          ),
                        ),
                      if (jobs.isEmpty)
                        Text(
                          context.tr(
                            "Enter or select command. ↑ and ↓ for the course.",
                          ),
                          style: geist(
                            13,
                            color: context.colors.mist,
                            mono: true,
                          ),
                        ),
                      for (final j in jobs) ...[
                        Text(
                          '› ${j["command"]}',
                          style: geist(14, color: _orange, mono: true),
                        ),
                        if (j["hint"] != null && j["id"].toString().length >= 8)
                          Text(
                            "#${j['id'].toString().substring(0, 8)} · ${j['effect']} · ${j['hint']} ${j['cliVersion'] ?? ''}",
                          ),
                        if (j['truncated'] == true)
                          Text(
                            context.tr("Reduced expenditure"),
                            style: TextStyle(color: context.colors.mist),
                          ),
                        SelectableText(
                          j['output'] as String,
                          // The web engine otherwise exposes an empty read-only
                          // editor until focus moves into the output.
                          semanticsLabel: kIsWeb ? j['output'] as String : null,
                          style: geist(
                            13,
                            color: context.colors.paper,
                            mono: true,
                            height: 1.5,
                          ),
                        ),
                        Text(
                          '${context.tr(_states[j["state"]] ?? "Unknown")} · ${j["elapsed"]} s · Exit ${j["code"] ?? "–"}',
                          style: geist(
                            12,
                            color: context.colors.line,
                            mono: true,
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                    ],
                  ),
                ),
              ),
              if (last?['confirm'] == true)
                FilledButton(
                  onPressed: ready && status?['write'] == true
                      ? () => send('confirm')
                      : null,
                  child: Text(context.tr("Apply preview in {0}", [project])),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  PopupMenuButton<String>(
                    tooltip: context.tr("Orders"),
                    onSelected: suggest,
                    itemBuilder: (_) => [
                      for (final cmd in commands)
                        PopupMenuItem(
                          value: cmd,
                          child: Text(cmd, style: geist(13, mono: true)),
                        ),
                    ],
                    icon: const Icon(Icons.list),
                  ),
                  Expanded(
                    child: Focus(
                      onKeyEvent: (_, event) {
                        final k = event.logicalKey;
                        if (event is! KeyDownEvent ||
                            (k != LogicalKeyboardKey.arrowUp &&
                                k != LogicalKeyboardKey.arrowDown)) {
                          return KeyEventResult.ignored;
                        }
                        cursor =
                            (cursor +
                                    (k == LogicalKeyboardKey.arrowUp ? -1 : 1))
                                .clamp(0, jobs.length)
                                .toInt();
                        suggest(
                          cursor == jobs.length
                              ? ''
                              : jobs[cursor]['command'] as String,
                        );
                        return KeyEventResult.handled;
                      },
                      child: TextField(
                        controller: input,
                        focusNode: focus,
                        style: geist(14, mono: true),
                        decoration: InputDecoration(
                          labelText: context.tr("CLI command"),
                        ),
                        onSubmitted: (_) {
                          if (ready && !running) send('start');
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed:
                        (busy && (!polling || cancelAfterPoll != null)) ||
                            (!running && !ready)
                        ? null
                        : () => send(running ? 'cancel' : 'start'),
                    child: Text(
                      running ? context.tr("Cancel") : context.tr("Start"),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
