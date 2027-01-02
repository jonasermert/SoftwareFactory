import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import 'package:factory_dashboard/platform/release_links.dart';
import 'native_hooks.dart';

class UpdatesDialog extends StatefulWidget {
  const UpdatesDialog({
    super.key,
    required this.request,
    this.open = openGithub,
  });
  final Future<String> Function(String, String) request;
  final void Function(String) open;
  @override
  State<UpdatesDialog> createState() => _UpdatesDialogState();
}

class _UpdatesDialogState extends State<UpdatesDialog> {
  Timer? timer;
  String? installed, latest;
  String status = 'loading';
  bool previews = false;
  DateTime? checked;

  @override
  void initState() {
    super.initState();
    send('version');
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> send(String action) async {
    if (action == 'check') {
      setState(() {
        status = 'checking';
        checked = null;
        latest = null;
      });
    }
    try {
      final result = jsonDecode(
        await widget.request(
          'updates',
          jsonEncode({
            'action': action,
            if (action == 'check') 'previews': previews,
          }),
        ),
      );
      if (!mounted) return;
      installed = result['installed'] ?? installed;
      if (action == 'version') previews = installed?.contains('-rc.') == true;
      status = result['status'] ?? 'error';
      latest = result['latest'];
      checked = DateTime.tryParse(result['checked'] ?? '')?.toLocal();
      if (status == 'checking') {
        timer = Timer(const Duration(milliseconds: 750), () => send('status'));
      }
      if ((status == 'available' || status == 'current') &&
          releaseLink(latest) == null) {
        status = 'error';
      }
    } catch (_) {
      status = 'error';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final busy = status == 'checking' || status == 'loading';
    final available = status == 'available';
    final message = switch (status) {
      'loading' => context.tr("Version is loaded …"),
      'idle' => context.tr(
        "The search only starts on click. The app does not download files.",
      ),
      'checking' => context.tr("Windows releases are being reviewed …"),
      'available' => context.tr(
        "Version {0} is available. Before installation, backup the profile folder and close the app.",
        [latest],
      ),
      'current' => context.tr(
        "No newer version found. Last suitable release: {0}.",
        [latest],
      ),
      'empty' => context.tr(
        "For this selection, there is still no complete Windows download.",
      ),
      'login' || 'vault' || 'cli' => context.tr(
        "Please under Projects → GitHub Sync Check the GitHub connection.",
      ),
      'missing' => context.tr(
        "No access to the releases. Please check the release for Software Factory.",
      ),
      'limited' => context.tr("GitHub-Limit erreicht. Please try again later."),
      'deferred' => context.tr(
        "An order is still in progress. Please restart the update check after completion.",
      ),
      'busy' => context.tr("Another test is underway. Please try again."),
      'network' => context.tr(
        "GitHub is not accessible. You can continue offline.",
      ),
      _ => context.tr("The test was incomplete. Please try again."),
    };
    return AlertDialog(
      backgroundColor: context.colors.panel,
      shape: const RoundedRectangleBorder(borderRadius: smallRadius),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label('Software Factory  /  Windows x64'),
          const SizedBox(height: 10),
          Text(
            context.tr("Version and Updates"),
            style: geist(28, weight: 700, spacing: -1),
          ),
        ],
      ),
      content: SizedBox(
        width: 465,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (installed != null) ...[
                Text(
                  context.tr("Installed · {0}", [installed]),
                  style: geist(15, mono: true, weight: 600),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: gold,
                  activeThumbColor: context.colors.ink,
                  title: Text(
                    context.tr("Include pre-versions"),
                    style: geist(16, weight: 600),
                  ),
                  value: previews,
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          previews = value;
                          status = 'idle';
                          latest = null;
                          checked = null;
                        }),
                ),
              ],
              if (busy) const LinearProgressIndicator(color: gold),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.colors.mist,
                  borderRadius: smallRadius,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (available) ...[
                      Text(
                        context.tr("Update Available"),
                        style: geist(
                          16,
                          weight: 700,
                          color: context.colors.green,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(context.tr(message), style: geist(14, height: 1.45)),
                    if (checked != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        context.tr("Last attempt · {0}", [
                          checked.toString().substring(0, 16),
                        ]),
                        style: geist(
                          12,
                          mono: true,
                          color: context.colors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: busy
                        ? null
                        : () => send(installed == null ? 'version' : 'check'),
                    icon: const Icon(Icons.refresh, size: 17),
                    label: Text(
                      installed == null
                          ? context.tr("Loading version")
                          : context.tr("Search for updates"),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => widget.open(
                      available ? releaseLink(latest)! : releases,
                    ),
                    child: Text(
                      available
                          ? context.tr("Opening the release")
                          : context.tr("All releases"),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr("Close")),
        ),
      ],
    );
  }
}
