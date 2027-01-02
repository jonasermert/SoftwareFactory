import 'dart:async';
import 'dart:convert';

import 'package:factory_core/orders.dart' show decodeUniqueJson;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart' show openGithub;

typedef _Row = Map<String, dynamic>;

const _status = {
  'running': 'Agent is working',
  'passed': 'Checks passed',
  'failed': 'Checks still fail. Continue on the branch yourself.',
  'limit': 'Stopped at the cost limit',
  'empty': 'The agent changed nothing',
  'cancelled': 'Cancelled',
  'interrupted': 'Interrupted by a restart',
  'error': 'Run failed',
};
const _steps = {
  'prepare': 'Preparing a copy of the project',
  'agent': 'The agent is writing',
  'check': 'Testing the change in a fresh container',
  'branch': 'Saving the branch',
};
const _errors = {
  'disabled': 'Start Docker Compose with compose/compose.agent.yaml first.',
  'busy': 'Another run is active.',
  'limit': 'Enter a limit between 0.50 and 100 US dollars.',
  'project': 'Agent runs need an available Flutter project.',
  'changed':
      'Card, order or project have changed. Export a new version of the order.',
  'conflicts': 'The order has open conflicts. The test run lists them.',
  'checkout': 'Connect the project folder first.',
  'commit': 'The commit of the order is missing in the project folder.',
  'budget': 'The project limit in US dollars is exhausted.',
  'offline': 'The agent containers do not answer. Check them with docker compose -f compose/compose.dart.yaml ps.',
  'key': 'The server has no API key. Set ANTHROPIC_API_KEY or connect your own key in your profile.',
  'connection':
      'Your Anthropic key is missing. Connect it again in your profile.',
  'gateway': 'The gateway is too old for this choice. Rebuild the agent image.',
  'local': 'The local model does not answer. Start its server and check AGENT_LOCAL_URL and AGENT_LOCAL_MODEL.',
  'agent':
      'Claude Code ended with an error. The output below shows the reason.',
  'worker': 'The container stopped before it was finished.',
  'patch': 'The change could not be applied.',
  'large': 'The change is too large for one order.',
  'protected': 'The change touches workflows, Git settings or links. Only a person may change them.',
  'branch': 'The branch has changed or already exists on GitHub.',
  'login': 'Sign in with GitHub to create a pull request.',
  'permission': 'GitHub does not allow this. The app needs write access to Contents and Pull requests.',
  'unpushed':
      'GitHub does not know the commit of the order yet. Push it first.',
  'network': 'GitHub is not reachable.',
  'push': 'The branch could not be pushed.',
  'pull': 'The branch is on GitHub, but the draft could not be created. Check it there.',
};

/// Starts Claude Code for a stored order and shows what came out of it.
class AgentRunPanel extends StatefulWidget {
  const AgentRunPanel({
    super.key,
    required this.order,
    required this.request,
    this.open = openGithub,
  });
  final _Row order;
  final Future<String> Function(String, String) request;
  final void Function(String) open;
  @override
  State<AgentRunPanel> createState() => _AgentRunPanelState();
}

class _AgentRunPanelState extends State<AgentRunPanel> {
  final limit = TextEditingController(text: '5.00');
  Timer? timer;
  _Row? state;
  String? error;
  bool busy = false;

  /// Whose key pays: 'own' or 'server'. A 'local' model costs nothing. Null
  /// until someone chooses.
  String? chosen;

  List<String> get sources => [
    for (final name in ['own', 'server', 'local'])
      if (state?['keys']?[name] == true) name,
  ];
  String? get source => sources.contains(chosen) ? chosen : sources.firstOrNull;

  List<_Row> get runs => (state?['runs'] as List? ?? []).cast<_Row>();

  @override
  void initState() {
    super.initState();
    unawaited(send('status'));
  }

  @override
  void dispose() {
    timer?.cancel();
    limit.dispose();
    super.dispose();
  }

  _Row _read(String text) {
    final result = decodeUniqueJson(text) as _Row;
    if (result['error'] != null) return result;
    final rows = result['runs'];
    if (result['enabled'] is! bool ||
        result['busy'] is! bool ||
        result['model'] is! String ||
        result['attempts'] is! int ||
        result['keys'] is! _Row ||
        result['keys'].values.any((value) => value is! bool) ||
        result['localModel'] is! String ||
        rows is! List ||
        rows.any(
          (row) =>
              row is! _Row ||
              row['id'] is! String ||
              row['project'] != widget.order['project'] ||
              row['task'] != widget.order['taskId'] ||
              row['version'] is! int ||
              !_status.containsKey(row['status']) ||
              !const [null, 'own', 'server', 'local'].contains(row['key']) ||
              row['spent'] is! num ||
              row['limit'] is! int ||
              row['attempt'] is! int ||
              row['output'] is! String ||
              (row['pull'] != null && row['pull'] is! int) ||
              (row['branch'] != null && row['branch'] is! String) ||
              (row['files'] ?? const []) is! List ||
              (row['checks'] ?? const []) is! List,
        )) {
      throw const FormatException();
    }
    return result;
  }

  Future<void> send(String action, [_Row more = const {}]) async {
    if (busy) return;
    timer?.cancel();
    setState(() => busy = true);
    var failed = false;
    try {
      final result = _read(
        await widget.request(
          'agent',
          jsonEncode({
            'action': action,
            'project': widget.order['project'],
            'task': widget.order['taskId'],
            ...more,
          }),
        ),
      );
      if (!mounted) return;
      setState(() {
        if (result['error'] case final String text) {
          error = _errors[text] ?? text;
        } else {
          state = result;
          if (action != 'status') error = null;
        }
      });
    } catch (_) {
      failed = true;
      if (mounted) setState(() => error = 'Agent status is not available.');
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (failed || runs.any((row) => row['status'] == 'running'))
          timer = Timer(const Duration(seconds: 2), () => send('status'));
      }
    }
  }

  Future<bool> _confirm(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 420, child: Text(text)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _startLocal() async {
    if (await _confirm(
          context.tr('Start the agent?'),
          context.tr(
            'The agent gets a copy of the project at the commit of this order. What it reads goes to the local model {0}, not to Anthropic. The run costs nothing and can take an hour or more. Your files and GitHub stay unchanged.',
            [state!['localModel']],
          ),
          context.tr('Start with the local model'),
        ) &&
        mounted) {
      await send('start', {
        'version': widget.order['version'],
        'sha256': widget.order['sha256'],
        'cents': 0,
        'key': 'local',
      });
    }
  }

  Future<void> start() async {
    if (source == 'local') return _startLocal();
    final value = double.tryParse(limit.text.trim().replaceAll(',', '.'));
    final cents = value == null || !value.isFinite ? 0 : (value * 100).round();
    if (cents < 50 || cents > 10000) {
      setState(() => error = _errors['limit']);
      return;
    }
    final payer = source;
    if (payer == null) return;
    final amount = (cents / 100).toStringAsFixed(2);
    if (await _confirm(
          context.tr('Start the agent?'),
          context.tr(
                'The agent gets a copy of the project at the commit of this order. What it reads goes to Anthropic. The run may cost up to {0} US dollars. Your files and GitHub stay unchanged.',
                [amount],
              ) +
              '\n\n' +
              context.tr(
                payer == 'own' ? 'Your own Anthropic key pays for this run.' : 'The Anthropic key of this server pays for this run, not yours.',
              ),
          context.tr('Start for up to \${0}', [amount]),
        ) &&
        mounted) {
      await send('start', {
        'version': widget.order['version'],
        'sha256': widget.order['sha256'],
        'cents': cents,
        'key': payer,
      });
    }
  }

  Future<void> draft(_Row run) async {
    if (await _confirm(
          context.tr('Create a draft pull request?'),
          context.tr(
            'This pushes {0} to {1} and opens a draft. It is not merged.',
            [run['branch'], widget.order['repository']],
          ),
          context.tr('Push and create draft'),
        ) &&
        mounted) {
      await send('draft', {'id': run['id']});
    }
  }

  Widget _run(_Row run, {required bool latest}) {
    final running = run['status'] == 'running';
    final passed = run['status'] == 'passed';
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (running)
          Text(
            context.tr('{0} · attempt {1} of {2}', [
              context.tr(
                _steps[run['step']] ?? 'Preparing a copy of the project',
              ),
              max1(run['attempt']),
              state!['attempts'],
            ]),
          ),
        if (run['key'] == 'local')
          Text(context.tr('Local model {0} · no cost', [run['model']]))
        else
          Text(
            context.tr('Cost · {0} of {1} US dollars', [
              (run['spent'] as num).toStringAsFixed(2),
              ((run['limit'] as int) / 100).toStringAsFixed(2),
            ]),
          ),
        if (const ['own', 'server'].contains(run['key']))
          Text(
            context.tr(
              run['key'] == 'own'
                  ? 'Paid with the personal key of {0}'
                  : 'Paid with the key of this server',
              [run['by']],
            ),
          ),
        if (run['error'] != null)
          Text(
            context.tr(_errors[run['error']] ?? 'Run failed'),
            style: TextStyle(color: context.colors.red),
          ),
        for (final check in (run['checks'] as List? ?? const []))
          Text('${check['code'] == 0 ? '✓' : '✗'} ${check['name']}'),
        if ((run['files'] as List? ?? const []).isNotEmpty)
          Text(
            context.tr('Changed files · {0}', [
              (run['files'] as List).join(', '),
            ]),
          ),
        if (run['branch'] != null)
          copyableText('git diff ${run['commit']} ${run['branch']}'),
        if ((run['output'] as String).isNotEmpty)
          ExpansionTile(
            key: ValueKey('agent-output-${run['id']}'),
            tilePadding: EdgeInsets.zero,
            title: Text(context.tr('Output')),
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  reverse: true,
                  child: copyableText(
                    run['output'],
                    style: geist(12, mono: true),
                  ),
                ),
              ),
            ],
          ),
        if (running)
          OutlinedButton(
            onPressed: busy ? null : () => send('cancel', {'id': run['id']}),
            child: Text(context.tr('Stop the agent')),
          ),
        if (run['pull'] != null)
          TextButton(
            onPressed: () => widget.open(
              'https://github.com/${widget.order['repository']}/pull/${run['pull']}',
            ),
            child: Text(
              context.tr('Open draft pull request #{0} ↗', [run['pull']]),
            ),
          )
        else if (passed)
          FilledButton(
            onPressed: busy ? null : () => draft(run),
            child: Text(context.tr('Create draft pull request')),
          ),
      ],
    );
    final title = Text(
      'v${run['version']} · ${context.tr(_status[run['status']]!)}',
      style: geist(
        14,
        weight: 600,
        color: passed ? context.colors.green : null,
      ),
    );
    return latest
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, lines],
          )
        : ExpansionTile(
            key: ValueKey('agent-run-${run['id']}'),
            tilePadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: title,
            children: [lines],
          );
  }

  static int max1(int attempt) => attempt < 1 ? 1 : attempt;

  @override
  Widget build(BuildContext context) {
    final data = state;
    final running = data?['busy'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 28),
        Text(context.tr('Let an agent do it'), style: geist(16, weight: 650)),
        if (error != null)
          liveMessage(
            context.tr(error!),
            urgent: true,
            style: TextStyle(color: context.colors.red),
          ),
        if (data != null && data['enabled'] != true)
          Text(
            context.tr(
              'Off. The guide "Agent runs" shows how to start Docker with an API key or a local model.',
            ),
          ),
        if (data?['enabled'] == true) ...[
          Text(
            context.tr(
              'Claude Code works in a closed container on a copy. You get a tested branch.',
            ),
          ),
          if (sources.isEmpty)
            Text(
              context.tr(
                'No Anthropic key and no local model yet. Connect a key under My account → Profile or set up a local model with the guide "Agent runs".',
              ),
            )
          else if (sources.length == 1)
            Text(
              context.tr(
                switch (source) {
                  'own' => 'Your own Anthropic key pays.',
                  'server' => 'The Anthropic key of this server pays.',
                  _ => 'The local model {0} does the work. It costs nothing.',
                },
                [data!['localModel']],
              ),
            )
          else
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(context.tr('Who pays?')),
                for (final name in sources)
                  ChoiceChip(
                    label: Text(
                      context.tr(switch (name) {
                        'own' => 'My key',
                        'server' => 'Server key',
                        _ => 'Local model · free',
                      }),
                    ),
                    selected: source == name,
                    onSelected: running
                        ? null
                        : (_) => setState(() => chosen = name),
                  ),
              ],
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (source != 'local')
                SizedBox(
                  width: 190,
                  child: TextField(
                    key: const ValueKey('agent-limit'),
                    controller: limit,
                    enabled: !running,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: InputDecoration(
                      labelText: context.tr('Cost limit in US dollars'),
                    ),
                  ),
                ),
              FilledButton(
                onPressed: busy || running || source == null ? null : start,
                child: Text(context.tr('Start agent')),
              ),
            ],
          ),
        ],
        for (final (index, run) in runs.indexed) ...[
          const SizedBox(height: 12),
          _run(run, latest: index == 0),
        ],
      ],
    );
  }
}
