import '../ui/ui.dart';

import 'dart:convert';

import '../appearance/design.dart';
import '../platform/stub.dart';

typedef _Map = Map<String, dynamic>;
const _labels = {'ok': 'Ready', 'blocked': 'Check', 'optional': 'Restricted'};

class SetupCheckPanel extends StatefulComponent {
  const SetupCheckPanel({
    super.key,
    required this.request,
    this.save = download,
    this.browser,
    this.onGuide,
  });

  /// Set while the setup guide is hidden.
  final VoidCallback? onGuide;
  final ({bool files, bool downloads})? browser;
  final Future<String> Function(String, String) request;
  final void Function(String, String) save;
  @override
  State<SetupCheckPanel> createState() => _SetupCheckPanelState();
}

class _SetupCheckPanelState extends State<SetupCheckPanel> {
  String get host => component.browser == null ? 'windows' : 'server';

  List<_Map> get local {
    final capabilities = component.browser;
    if (capabilities == null) return [];
    return [
      {
        'id': 'session',
        'name': context.tr("Session"),
        'state': 'ok',
        'next': context.tr("The logged-in session reaches the local API."),
      },
      {
        'id': 'files',
        'name': context.tr("Report import"),
        'state': capabilities.files ? 'ok' : 'optional',
        'next': capabilities.files
            ? context.tr("The browser can read JSON reports.")
            : context.tr(
                "Use a browser with support for File.text for import.",
              ),
      },
      {
        'id': 'downloads',
        'name': context.tr("File export"),
        'state': capabilities.downloads ? 'ok' : 'optional',
        'next': capabilities.downloads
            ? context.tr("The browser supports file downloads.")
            : context.tr("For exports, use a browser with blob downloads."),
      },
    ];
  }

  bool busy = false;
  String? error;
  String? at;
  List<_Map> checks = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = jsonDecode(
        await component.request('overview', '{"action":"setupCheck"}'),
      ) as _Map;
      if (data['schema'] != 'softwarefactory.setup.v1' ||
          data['host'] != host ||
          data['at'] is! String ||
          DateTime.tryParse(data['at']) == null)
        throw const FormatException();
      final next = (data['checks'] as List).cast<_Map>();
      for (final item in next) {
        if (item['name'] is! String ||
            item['next'] is! String ||
            item['id'] is! String ||
            !RegExp(r'^[a-zA-Z0-9._-]{1,64}$').hasMatch(item['id']) ||
            !_labels.containsKey(item['state'])) {
          throw const FormatException();
        }
      }
      if (!mounted) return;
      setState(() {
        checks = next;
        at = data['at'];
      });
    } catch (_) {
      if (mounted)
        setState(() {
          error = 'Device not testable. Check local engine and try again.';
          checks = [];
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void export() {
    component.save(
      'setup',
      const JsonEncoder.withIndent('  ').convert({
        'schema': 'softwarefactory.setup.v1',
        'host': host,
        if (component.browser != null)
          'browser': [
            for (final row in local) {'id': row['id'], 'state': row['state']},
          ],
        'at': at,
        'checks': [
          for (final row in checks) {'id': row['id'], 'state': row['state']},
        ],
      }),
    );
  }

  @override
  Component build(BuildContext context) {
    final count = [
      ...checks,
      ...local,
    ].where((row) => row['state'] != 'ok').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          component.browser == null
              ? context.tr("Establishment check · Windows-Host")
              : context.tr("Establishment check"),
          style: geist(21, weight: 700),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: busy ? null : load,
              child: Text(context.tr("Check again")),
            ),
            FilledButton(
              onPressed:
                  busy ||
                      checks.isEmpty ||
                      component.browser?.downloads == false
                  ? null
                  : export,
              child: Text(context.tr("Export diagnostics")),
            ),
            if (component.onGuide != null)
              OutlinedButton(
                onPressed: component.onGuide,
                child: Text(context.tr("Show setup guide")),
              ),
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          liveMessage(
            context.tr(error!),
            style: TextStyle(color: context.colors.red),
          ),
        if (checks.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            count == 0
                ? context.tr("All audited requirements met")
                : context.tr("Instructions for the installation · {0}", [
                    count,
                  ]),
            style: geist(17, weight: 650),
          ),
          Text('Revision · $at'),
          for (final group in [
            ('Server', checks),
            if (component.browser != null) ('Browser', local),
          ]) ...[
            if (component.browser != null)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Text(group.$1, style: geist(18, weight: 700)),
              ),
            for (final check in group.$2)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${check["name"]} · ${context.tr(_labels[check["state"]] ?? "Unknown")}',
                      style: geist(
                        16,
                        weight: 650,
                        color: check['state'] == 'blocked'
                            ? context.colors.red
                            : context.colors.ink,
                      ),
                    ),
                    Text(check['next']),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 16),
          Text(
            context.tr(
              "The JSON export contains only test identifiers, results, environment and time.",
            ),
          ),
        ],
      ],
    );
  }
}
