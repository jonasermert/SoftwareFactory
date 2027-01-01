import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart' show openGithub;

typedef _Row = Map<String, dynamic>;

const _keysPage = 'https://platform.claude.com/settings/keys';
const _errors = {
  'disabled': 'Start Docker Compose with compose/compose.agent.yaml first.',
  'key-format': 'This is not an Anthropic API key. It starts with sk-ant-. Admin keys do not work.',
  'key-invalid': 'Anthropic does not accept this key.',
  'key-billing': 'Anthropic reports a billing problem for this key.',
  'key-permission': 'This key may not use the Anthropic API.',
  'key-model': 'This key has no access to the model of the agent runs.',
  'key-offline':
      'Anthropic could not check the key. Nothing was saved. Try again.',
  'storage': 'The key could not be saved.',
};

/// Connects the personal Anthropic API key of the signed-in person. The server
/// never sends the key back, so there is nothing to show but its state.
class AnthropicConnectionPanel extends StatefulWidget {
  const AnthropicConnectionPanel({
    super.key,
    required this.request,
    this.open = openGithub,
  });
  final Future<String> Function(String, String) request;
  final void Function(String) open;
  @override
  State<AnthropicConnectionPanel> createState() => _ConnectionState();
}

class _ConnectionState extends State<AnthropicConnectionPanel> {
  _Row? state;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(send('connection'));
  }

  Future<void> send(String action, [_Row more = const {}]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = jsonDecode(
        await widget.request('agent', jsonEncode({'action': action, ...more})),
      ) as _Row;
      if (!mounted) return;
      if (result['connected'] is bool) {
        state = result;
      } else {
        error = _errors[result['error']] ?? 'The connection is not available.';
      }
    } catch (_) {
      error = 'The connection is not available.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> connect() async {
    final key = await showDialog<String>(
      context: context,
      builder: (_) => _KeyDialog(open: widget.open),
    );
    if (key != null && mounted) await send('connect', {'key': key});
  }

  Future<void> disconnect() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Disconnect Anthropic?')),
        content: SizedBox(
          width: 420,
          child: Text(
            context.tr(
              'The key is deleted here and your running agent stops. The key itself stays valid until you delete it at Anthropic.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Disconnect')),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await send('disconnect');
  }

  @override
  Widget build(BuildContext context) {
    final data = state;
    if (data == null) return const SizedBox.shrink();
    final connected = data['connected'] == true, lost = data['lost'] == true;
    // Only administrators can start agents. Others can still clean up.
    if (data['allowed'] != true && !connected && !lost)
      return const SizedBox.shrink();
    final ready = data['enabled'] == true && data['allowed'] == true;
    final muted = geist(14, color: context.colors.muted);
    return Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.line),
        borderRadius: smallRadius,
        color: context.colors.panel,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr('Anthropic API'), style: geist(18, weight: 650)),
          const SizedBox(height: 6),
          Text(
            connected
                ? context.tr('Connected since {0}', [
                    '${data['since']}'.split('T').first,
                  ])
                : lost
                ? context.tr(
                    'The saved key can no longer be read. Connect it again.',
                  )
                : context.tr('Not connected'),
            style: geist(
              14,
              weight: 600,
              color: connected
                  ? context.colors.green
                  : lost
                  ? context.colors.red
                  : context.colors.muted,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Optional. With your own key, Anthropic bills the agent runs you start to you. Nobody else can start a run with it.',
            ),
            style: muted,
          ),
          if (data['enabled'] != true)
            Text(
              context.tr(
                'Agent runs are off. The guide "Agent runs" shows how to switch them on.',
              ),
              style: muted,
            ),
          if (error != null)
            liveMessage(
              context.tr(error!),
              urgent: true,
              style: geist(14, color: context.colors.red),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (ready)
                OutlinedButton(
                  onPressed: busy ? null : connect,
                  child: Text(
                    connected
                        ? context.tr('Replace key')
                        : context.tr('Connect Anthropic'),
                  ),
                ),
              if (connected || lost)
                OutlinedButton(
                  onPressed: busy ? null : disconnect,
                  child: Text(context.tr('Disconnect')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KeyDialog extends StatefulWidget {
  const _KeyDialog({required this.open});
  final void Function(String) open;
  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  final input = TextEditingController();

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void submit() {
    final key = input.text.trim();
    if (key.isNotEmpty) Navigator.pop(context, key);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 24),
    title: Text(context.tr('Connect Anthropic')),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(
                'Create a separate key with a spending limit for Software Factory. The server asks Anthropic whether the key works, without a model request, and saves it encrypted. It is never shown again.',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                'Whoever runs this server could technically still read it. Only connect a key if you trust them.',
              ),
            ),
            TextButton(
              onPressed: () => widget.open(_keysPage),
              child: Text(context.tr('Open keys at Anthropic ↗')),
            ),
            TextField(
              key: const ValueKey('anthropic-key'),
              controller: input,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              autofocus: true,
              autofillHints: null,
              decoration: InputDecoration(labelText: context.tr('API key')),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => submit(),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Cancel')),
      ),
      FilledButton(
        onPressed: input.text.trim().isEmpty ? null : submit,
        child: Text(context.tr('Check and connect')),
      ),
    ],
  );
}
