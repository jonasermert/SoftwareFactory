import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;

/// Connects one project with n8n. The key is only kept in this widget and
/// disappears with it.
class AutomationAccess extends StatefulWidget {
  const AutomationAccess({
    super.key,
    required this.request,
    required this.project,
    required this.data,
    required this.onChanged,
  });
  final Future<String> Function(String, String) request;
  final String project;
  final _Map data;
  final ValueChanged<_Map> onChanged;

  @override
  State<AutomationAccess> createState() => _AutomationAccessState();
}

class _AutomationAccessState extends State<AutomationAccess> {
  late final host = TextEditingController(text: access['host'] as String);
  String? secret, checked, problem;
  bool busy = false, copied = false;
  Timer? timer;

  _Map get access => widget.data['access'] as _Map;
  bool get connected => widget.data['connected'] == true;
  bool get managed => access['managed'] == true;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void didUpdateWidget(AutomationAccess old) {
    super.didUpdateWidget(old);
    _wait();
  }

  @override
  void dispose() {
    timer?.cancel();
    host.dispose();
    super.dispose();
  }

  /// Looks for the first call from n8n while a new key waits for it.
  void _wait() {
    if (!connected || access['seen'] != null) {
      timer?.cancel();
      timer = null;
    } else {
      timer ??= Timer.periodic(const Duration(seconds: 5), (_) async {
        if (busy) return;
        try {
          final result = await _ask('list');
          if (mounted && !busy) widget.onChanged(result);
        } catch (_) {
          // The next look tries again.
        }
      });
    }
  }

  Future<_Map> _ask(String action, [String? address]) async {
    final result = jsonDecode(
      await widget.request(
        'automation',
        jsonEncode({
          'project': widget.project,
          'action': action,
          if (address != null) 'host': address,
        }),
      ),
    ) as _Map;
    if (result['access'] is! Map || result['runs'] is! List)
      throw const FormatException();
    return result;
  }

  Future<void> _change(String action, {String? address}) async {
    setState(() {
      busy = true;
      problem = checked = null;
      copied = false;
    });
    try {
      final result = await _ask(action, address);
      if (!mounted) return;
      setState(() {
        if (action == 'key') secret = result['key'] as String;
        if (action == 'revoke') secret = null;
        if (action == 'check') checked = result['check'] as String;
        if (action == 'address') host.text = result['access']['host'] as String;
      });
      widget.onChanged(result);
    } catch (_) {
      if (mounted)
        setState(
          () => problem = action == 'address'
              ? "Address not saved. Enter a name such as factory.example.com."
              : "Change not confirmed. Check your admin session and try again.",
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _confirm(
    String title,
    String text,
    String button,
    String action,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(title)),
        content: Text(context.tr(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr("Cancel")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr(button)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _change(action);
  }

  String _date(Object? time) =>
      DateTime.parse(time as String).toLocal().toString().substring(0, 16);

  Widget _note(String text, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(text, style: geist(14, color: color ?? context.colors.muted)),
  );

  Widget _value(String name, String value) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label(context.tr(name)),
        const SizedBox(height: 2),
        SelectableText(value, style: geist(14, mono: true)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final others = (access['projects'] as List)
        .where((key) => key != widget.project)
        .join(', ');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr("Connection to n8n"), style: geist(16, weight: 700)),
          if (managed)
            _note(
              context.tr(
                "The server settings define this key. Change FACTORY_N8N_SHA256 there.",
              ),
            )
          else if (!connected)
            _note(
              context.tr(
                "Create a key so n8n can start the checks of this project. Every project has its own key.",
              ),
            )
          else
            _note(context.tr("Key created on {0}", [_date(access['created'])])),
          if (connected)
            Semantics(
              liveRegion: true,
              child: access['seen'] != null
                  ? _note(
                      context.tr("Last call from n8n: {0}", [
                        _date(access['seen']),
                      ]),
                      color: context.colors.green,
                    )
                  : _note(context.tr("Waiting for the first call from n8n …")),
            ),
          if (access['rejected'] != null)
            _note(
              context.tr(
                "A call with a wrong or missing key was rejected on {0}. Check the credential in n8n.",
                [_date(access['rejected'])],
              ),
              color: context.colors.red,
            ),
          if (others.isNotEmpty)
            _note(context.tr("Also connected: {0}", [others])),
          if (secret != null) ..._instructions(),
          if (!managed) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (!connected)
                  FilledButton(
                    onPressed: busy ? null : () => _change('key'),
                    child: Text(context.tr("Create key")),
                  )
                else ...[
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => _confirm(
                            "Replace the key?",
                            "n8n cannot reach this project until you enter the new key there.",
                            "Replace key",
                            'key',
                          ),
                    child: Text(context.tr("Replace key")),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => _confirm(
                            "Disconnect n8n?",
                            "The key stops working at once. Results stay in the dashboard.",
                            "Disconnect n8n",
                            'revoke',
                          ),
                    child: Text(context.tr("Disconnect n8n")),
                  ),
                ],
              ],
            ),
          ],
          if (connected) ..._address(),
          if (problem != null)
            Semantics(
              liveRegion: true,
              child: _note(context.tr(problem!), color: context.colors.red),
            ),
        ],
      ),
    );
  }

  List<Widget> _instructions() => [
    const SizedBox(height: 14),
    Text(
      context.tr("Copy the key now. It is shown only once."),
      style: geist(14, weight: 700),
    ),
    _value("Key", secret!),
    const SizedBox(height: 8),
    OutlinedButton.icon(
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: secret!));
        if (mounted) setState(() => copied = true);
      },
      icon: Icon(copied ? Icons.check : Icons.copy),
      label: Text(context.tr(copied ? "Copied" : "Copy key")),
    ),
    const SizedBox(height: 14),
    Text(context.tr("Next steps in n8n"), style: geist(14, weight: 700)),
    _note(
      context.tr(
        "1. Create a Header Auth credential. Enter the name below and the key as its value.",
      ),
    ),
    _value("Header name", 'X-Factory-Automation'),
    _note(context.tr("2. Import a workflow and select the credential in it.")),
    _note(context.tr("3. Use this address and run the workflow once.")),
    _value("Address for n8n", access['address'] as String),
  ];

  List<Widget> _address() {
    final locked = access['hostManaged'] == true;
    final saved = access['host'] as String;
    final (text, good) = switch (checked) {
      'ok' => (
        "The address reaches Software Factory. The dashboard stays closed there.",
        true,
      ),
      'host' => (
        "Software Factory refuses this address. Check the name and leave the Host header of the tunnel unchanged.",
        false,
      ),
      'open' => (
        "Stop the tunnel. This address shows more than the n8n routes.",
        false,
      ),
      'other' => ("Another server answers at this address.", false),
      'unreachable' => (
        "The address does not answer. Check that the tunnel is running.",
        false,
      ),
      _ => (null, false),
    };
    return [
      const SizedBox(height: 18),
      Text(
        context.tr("Public address for n8n Cloud"),
        style: geist(14, weight: 700),
      ),
      _note(
        context.tr(
          locked
              ? "The server settings define this address. Change FACTORY_N8N_HOST there."
              : "Only needed if n8n runs in the cloud. Enter the name of your tunnel. It applies to all projects.",
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 320,
            child: TextField(
              controller: host,
              enabled: !locked && !busy,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: context.tr("Public address"),
                hintText: 'factory.example.com',
              ),
              onChanged: (_) => setState(() => checked = null),
            ),
          ),
          if (!locked)
            OutlinedButton(
              onPressed: busy || host.text.trim() == saved
                  ? null
                  : () => _change('address', address: host.text),
              child: Text(context.tr("Save address")),
            ),
          if (saved.isNotEmpty)
            OutlinedButton(
              onPressed: busy || host.text.trim() != saved
                  ? null
                  : () => _change('check'),
              child: Text(context.tr("Check address")),
            ),
        ],
      ),
      if (text != null)
        Semantics(
          liveRegion: true,
          child: _note(
            context.tr(text),
            color: good ? context.colors.green : context.colors.red,
          ),
        ),
    ];
  }
}
