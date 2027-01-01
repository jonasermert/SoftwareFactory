import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart';

typedef _Map = Map<String, dynamic>;
const _messages = {
  'owner': 'GitHub account not recognized. Please sign in again.',
  'cli': 'GitHub CLI is not available. Please run gh auth login and reconnect.',
  'vault': 'Windows credential management not available.',
  'login': 'Please renew the GitHub connection.',
  'client': 'Check client ID and device registration of the GitHub app.',
  'expired': 'The code has expired. Please re-register.',
  'denied': 'GitHub has refused to register.',
  'limited': 'GitHub-Limit erreicht. Try again later.',
  'missing': 'Check repository access and app permissions.',
  'network': 'GitHub could not be fully accessed.',
  'storage': 'Local catalogue could not be stored.',
  'damaged':
      'Damaged catalogue as github-damaged... secured. Please reconnect.',
  'cancelled': 'Synchronization terminated.',
  'busy': 'Synchronization is already running.',
};
String _message(String? code) =>
    _messages[code] ??
    'Retrieval incomplete. The previous catalogue is preserved.';

class GithubSync extends StatefulWidget {
  const GithubSync({
    super.key,
    required this.request,
    required this.onUpdated,
    this.open = openGithub,
  });
  final Future<String> Function(String, String) request;
  final Future<void> Function() onUpdated;
  final void Function(String) open;
  @override
  State<GithubSync> createState() => _GithubSyncState();
}

class _GithubSyncState extends State<GithubSync> {
  final client = TextEditingController();
  Timer? timer;
  _Map data = {};
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    send('status');
  }

  @override
  void dispose() {
    timer?.cancel();
    client.dispose();
    super.dispose();
  }

  Future<void> send(String action, {bool? enabled}) async {
    if (busy) return;
    timer?.cancel();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = jsonDecode(
        await widget.request(
          'catalog',
          jsonEncode({
            'action': action,
            if (action == 'begin') 'client': client.text.trim(),
            if (enabled != null) 'enabled': enabled,
          }),
        ),
      ) as _Map;
      if (!mounted) return;
      if (result['error'] != null) {
        error = _message(result['error']);
        data.remove('code');
        return;
      }
      final wasRunning = data['running'] == true;
      data = result;
      if (result['code'] != null) {
        if (action == 'begin') widget.open('https://github.com/login/device');
        timer = Timer(
          Duration(seconds: result['interval'] as int),
          () => send('poll'),
        );
      } else if (result['running'] == true) {
        timer = Timer(const Duration(seconds: 2), () => send('status'));
      } else if (wasRunning || action == 'disconnect') {
        await widget.onUpdated();
      }
    } catch (_) {
      error = 'Check the local engine connection.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget history(_Map entry) {
    final ok = entry['status'] == 'ok';
    final changes = (entry['changes'] as List? ?? []).cast<String>();
    final date = DateTime.parse(entry['time'])
        .toLocal()
        .toString()
        .substring(0, 16);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: Icon(
        ok ? Icons.check_circle_outline : Icons.info_outline,
        color: ok ? context.colors.green : context.colors.muted,
      ),
      title: Text(date, style: geist(13, mono: true)),
      subtitle: Text(
        ok
            ? context.tr(
                "{0} Flutter · {1} new · {2} renamed · {3} not reachable",
                [
                  entry['active'],
                  entry['added'],
                  entry['renamed'],
                  entry['missing'],
                ],
              )
            : _message(entry['status']),
        style: geist(13, color: context.colors.muted),
      ),
      children: [
        if (ok)
          Align(
            alignment: Alignment.centerLeft,
            child: SelectableText(
              [
                context.tr("{0} repositories · {1} not testable", [
                  entry['scanned'],
                  entry['skipped'],
                ]),
                ...changes,
              ].join('\n'),
              style: geist(12, mono: true, height: 1.55),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = data['mode'] == 'github';
    final connected =
        signedIn || data['mode'] == 'app' || data['mode'] == 'cli';
    final running = data['running'] == true;
    final entries = (data['history'] as List? ?? []).cast<_Map>();
    final code = data['code'];
    final total = data['total'] ?? 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label('GitHub'),
            const SizedBox(height: 10),
            Text(
              context.tr("Synchronize Flutter projects"),
              style: geist(24, weight: 700, spacing: -.7),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                "The factory reads your repositories and those of your organizations that you can write to. Forks are excluded. Tasks remain in case of renaming or lack of access.",
              ),
              style: geist(14, color: context.colors.muted, height: 1.5),
            ),
            const SizedBox(height: 18),
            if (error != null)
              liveMessage(
                context.tr(error!),
                style: geist(14, color: context.colors.red),
              ),
            if (data.isEmpty && busy)
              const LinearProgressIndicator(color: gold)
            else if (code != null) ...[
              Text(
                context.tr(
                  "This code is set out in github.com/login/device Enter and check the app.",
                ),
              ),
              SelectableText(
                code,
                style: geist(28, mono: true, weight: 700, spacing: 2),
              ),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () =>
                        widget.open('https://github.com/login/device'),
                    child: Text(context.tr("GitHub opens again")),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => send('cancel'),
                    child: Text(context.tr("Cancel sign-in")),
                  ),
                ],
              ),
            ] else if (connected) ...[
              Text(
                signedIn
                    ? context.tr("Connected through your GitHub sign-in")
                    : data['mode'] == 'cli'
                    ? context.tr("Connection via GitHub CLI")
                    : context.tr("Connecting to GitHub App"),
                style: geist(15, weight: 600),
              ),
              if (!signedIn)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: gold,
                  activeThumbColor: context.colors.ink,
                  title: Text(
                    context.tr("Automatically synchronize after registration"),
                  ),
                  value: data['auto'] == true,
                  onChanged: busy || running
                      ? null
                      : (value) => send('auto', enabled: value),
                ),
              if (running) ...[
                LinearProgressIndicator(
                  value: total > 0 ? data['current'] / total : null,
                  color: gold,
                ),
                const SizedBox(height: 10),
                Text(
                  total > 0
                      ? context.tr("{0} of {1} Repositories", [
                          data['current'],
                          total,
                        ])
                      : context.tr("Repository list is loaded …"),
                ),
              ],
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (running)
                    OutlinedButton(
                      onPressed: busy ? null : () => send('cancel'),
                      child: Text(context.tr("Cancel")),
                    )
                  else ...[
                    FilledButton.icon(
                      onPressed: busy ? null : () => send('sync'),
                      icon: const Icon(Icons.sync),
                      label: Text(context.tr("Now synchronize")),
                    ),
                    if (!signedIn)
                      OutlinedButton(
                        onPressed: busy ? null : () => send('disconnect'),
                        child: Text(
                          context.tr(
                            "Disconnection between the two connections",
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ] else ...[
              Text(
                context.tr(
                  "When connecting, the first adjustment starts. The automatic start can then be switched off.",
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: busy ? null : () => send('cli'),
                  child: Text(context.tr("Use the signed-in GitHub CLI")),
                ),
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  context.tr(
                    "Sign in through the browser with your GitHub app",
                  ),
                ),
                children: [
                  TextField(
                    controller: client,
                    decoration: InputDecoration(
                      labelText: context.tr("Public client ID"),
                      helperText: context.tr("No token or client secret."),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: busy ? null : () => send('begin'),
                    child: Text(context.tr("Start device sign-in")),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 22),
            label(context.tr("History  /  Last 20 syncs")),
            if (entries.isEmpty)
              Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(context.tr("No reconciliation yet completed.")),
              ),
            for (final entry in entries) history(entry),
          ],
        ),
      ),
    );
  }
}
