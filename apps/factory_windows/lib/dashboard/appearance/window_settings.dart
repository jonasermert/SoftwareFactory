import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';

class WindowSettings extends StatefulWidget {
  const WindowSettings({super.key});
  static const channel = MethodChannel('softwarefactory/window');

  @override
  State<WindowSettings> createState() => _WindowSettingsState();
}

class _WindowSettingsState extends State<WindowSettings> {
  Map<String, bool>? state;
  bool pending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    apply('state');
  }

  Future<void> apply(String command, [bool? value]) async {
    if (pending) return;
    setState(() {
      pending = true;
      error = null;
    });
    try {
      final result = await WindowSettings.channel.invokeMapMethod<String, bool>(
        command,
        value,
      );
      if (!mounted) return;
      if (result == null ||
          ![
            'tray',
            'minimize',
            'startup',
            'pinned',
          ].every(result.containsKey)) {
        throw const FormatException();
      }
      state = result;
      if (command == 'hide') Navigator.of(context).pop();
    } catch (_) {
      error = command == 'state'
          ? 'Window options could not be charged.'
          : 'Windows could not accept the change.';
    } finally {
      if (mounted) setState(() => pending = false);
    }
  }

  Widget option(
    String key,
    String title,
    String hint, {
    bool available = true,
  }) {
    return SwitchListTile(
      value: state![key]!,
      contentPadding: EdgeInsets.zero,
      activeTrackColor: gold,
      activeThumbColor: ink,
      title: Text(title, style: geist(16, weight: 600)),
      subtitle: Text(
        hint,
        style: geist(13, color: context.colors.muted, height: 1.4),
      ),
      onChanged: pending || !available ? null : (value) => apply(key, value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tray = state?['tray'] == true;
    return AlertDialog(
      backgroundColor: context.colors.panel,
      shape: const RoundedRectangleBorder(borderRadius: smallRadius),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label('Software Factory  /  Windows'),
          const SizedBox(height: 10),
          Text(
            context.tr("Window and start"),
            style: geist(28, weight: 700, spacing: -1),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state == null && pending)
                const LinearProgressIndicator(color: gold),
              if (state != null) ...[
                option(
                  'minimize',
                  context.tr("Minimize in the info area"),
                  tray
                      ? context.tr(
                          "Open again via the golden symbol next to the clock.",
                        )
                      : context.tr(
                          "No symbol available. The window remains in the taskbar.",
                        ),
                  available: tray || state!['minimize'] == true,
                ),
                const Divider(),
                option(
                  'pinned',
                  context.tr("Always in the foreground"),
                  context.tr("Applies until the app is terminated."),
                ),
                const Divider(),
                option(
                  'startup',
                  context.tr("Starting with Windows"),
                  context.tr(
                    "Opens this installation on your next Windows sign-up.",
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  context.tr(
                    "Hide the session open. With x you can end the app.",
                  ),
                  style: geist(13, color: context.colors.muted, height: 1.4),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                liveMessage(
                  context.tr(error!),
                  style: geist(14, color: context.colors.red),
                ),
                TextButton(
                  onPressed: pending ? null : () => apply('state'),
                  child: Text(context.tr("Reload")),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (tray)
          OutlinedButton.icon(
            onPressed: pending ? null : () => apply('hide'),
            icon: const Icon(Icons.visibility_off_outlined, size: 18),
            label: Text(context.tr("Hide")),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr("Finished")),
        ),
      ],
    );
  }
}
