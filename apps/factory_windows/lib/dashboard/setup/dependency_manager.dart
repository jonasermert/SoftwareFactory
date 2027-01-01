import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../quality/checks.dart';

typedef _Map = Map<String, dynamic>;
typedef _Request = Future<String> Function(String, String);

class DependencyManager extends StatefulWidget {
  const DependencyManager({
    super.key,
    required this.request,
    required this.desktop,
  });
  final _Request request;
  final bool desktop;
  @override
  State<DependencyManager> createState() => _DependencyManagerState();
}

class _DependencyManagerState extends State<DependencyManager> {
  List<_Map> projects = [];
  bool loading = false, error = false, tools = false;
  String query = '', filter = 'All';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = false;
    });
    try {
      final data = jsonDecode(
        await widget.request('overview', '{"action":"packages"}'),
      );
      projects = (data['projects'] as List).cast<_Map>();
      tools = data['tools'] == true;
    } catch (_) {
      error = true;
      projects = [];
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> checks(_Map row) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ChecksDialog(
        project: row['key'],
        name: row['repository'],
        directory: row['directory'],
        webHost: !widget.desktop,
        request: widget.request,
      ),
    );
    if (mounted) await load();
  }

  Future<void> upgrade(_Map row, _Map pkg) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          PackageUpgrade(project: row, package: pkg, request: widget.request),
    );
    if (mounted) await load();
  }

  List<_Map> packages(_Map p) => (p['packages'] as List).cast<_Map>();
  @override
  Widget build(BuildContext context) {
    final versions = <String, Set<String>>{};
    int updates = 0;
    for (final project in projects) {
      for (final p in packages(project)) {
        if (p['current'] != null)
          (versions[p['name']] ??= {}).add(p['current']);
        if (p['latest'] != null) updates++;
      }
    }
    bool visible(_Map row, _Map p) =>
        '${row["repository"]} ${p["name"]}'.toLowerCase().contains(query) &&
        switch (filter) {
          'Updates' => p['latest'] != null,
          'Version differences' => (versions[p['name']]?.length ?? 0) > 1,
          'Dev' => p['dev'] == true,
          _ => true,
        };
    final results = <Widget>[];
    for (final row in projects) {
      final hits = packages(row).where((p) => visible(row, p)).toList();
      if (hits.isEmpty &&
          !(filter == 'All' &&
              row['repository'].toString().toLowerCase().contains(query)))
        continue;
      results.add(
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.colors.panel,
            borderRadius: smallRadius,
            border: Border.all(color: context.colors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(row['repository'], style: geist(17, weight: 700)),
                  if (tools && row['directory'] != null)
                    OutlinedButton.icon(
                      onPressed: () => checks(row),
                      icon: const Icon(Icons.sync, size: 17),
                      label: Text(context.tr("Opening the package check")),
                    ),
                ],
              ),
              Text(
                row['error'] != null
                    ? context.tr("Check checkout or package files.")
                    : row['checked'] == null
                    ? context.tr("No successful package query yet.")
                    : context.tr("Packet interrogation · {0} UTC", [
                        row["checked"]
                            .toString()
                            .substring(0, 16)
                            .replaceFirst("T", " "),
                      ]),
                style: geist(13, color: context.colors.muted),
              ),
              for (final p in hits) ...[
                const Divider(height: 22),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p["name"]}${p["dev"] ? " · dev" : ""}',
                          style: geist(15, weight: 700, mono: true),
                        ),
                        Text(
                          context.tr("Specification {0} · Installed {1}", [
                            p["constraint"],
                            p["current"] ?? "–",
                          ]),
                          style: geist(13),
                        ),
                        if (p['latest'] != null)
                          Text(
                            context.tr("Resolvable {0} · Latest version {1}", [
                              p["resolvable"] ?? "–",
                              p["latest"],
                            ]),
                            style: geist(
                              13,
                              weight: 600,
                              color: context.colors.green,
                            ),
                          ),
                        if ((versions[p['name']]?.length ?? 0) > 1)
                          Text(
                            context.tr("Comparison · {0}", [
                              (versions[p["name"]]!.toList()..sort()).join(
                                " / ",
                              ),
                            ]),
                            style: geist(13, color: context.colors.muted),
                          ),
                      ],
                    ),
                    if (tools && p['current'] != null)
                      TextButton(
                        onPressed: () => upgrade(row, p),
                        child: Text(context.tr("Checking for updates")),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr("Dependency Manager"),
                style: geist(22, weight: 700),
              ),
            ),
            IconButton(
              tooltip: context.tr("Reloading packages"),
              onPressed: loading ? null : load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (loading) const LinearProgressIndicator(color: gold),
        Text(
          context.tr(
            "{0} Checkouts · {1} Packages with Lock Version · {2} Reported updates",
            [projects.length, versions.length, updates],
          ),
          style: geist(15, weight: 600),
        ),
        const SizedBox(height: 8),
        Text(
          context.tr(
            "Direct dependencies from pubspec.yaml and pubspec.lock. For current version notes, select ”Open package check” first and then ”Check packages”. Missing information is not a confirmation of timeliness.",
          ),
          style: geist(13, color: context.colors.muted, height: 1.45),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 220,
              child: TextField(
                decoration: InputDecoration(
                  isDense: true,
                  hintText: context.tr("Search for project or package"),
                ),
                onChanged: (v) =>
                    setState(() => query = v.trim().toLowerCase()),
              ),
            ),
            for (final f in ['All', 'Updates', 'Version differences', 'Dev'])
              ChoiceChip(
                label: Text(context.tr(f)),
                selected: filter == f,
                onSelected: (_) => setState(() => filter = f),
              ),
          ],
        ),
        if (error)
          Text(context.tr("Package data could not be loaded."))
        else if (!loading && projects.isEmpty)
          Text(context.tr("Please assign a Flutter checkout first."))
        else if (!loading && results.isEmpty)
          Text(context.tr("No suitable packages.")),
        ...results,
      ],
    );
  }
}

const _states = {
  "securityStale": "Current OSV data missing. Reloading safety messages.",
  "securityBlocked": "The update does not fix the finding or bring new known risks. No takeover.",
  "securityChanged": "Findings have changed. Please check again.",
  'copy': 'Prepare checkout …',
  'upgrade': 'Dissolve versions …',
  'analyze': 'Flutter analysis is underway …',
  'test': 'Regression tests are underway …',
  'ready': 'Analysis and tests passed. Checking for changes.',
  'sync': 'Lockfile taken over. Update local package data …',
  'applied':
      'Update taken over. The modified pubspec.lock is not yet committed.',
  'syncFailed':
      'Lockfile updated. Run flutter pub get to refresh package data.',
  'unchanged': 'No other compatible version available.',
  'analyzeFailed': 'Analysis failed. No takeover.',
  'testFailed': 'Regression tests failed. No takeover.',
  'upgradeFailed': 'Packet resolution failed. Check cache and version limits.',
  'changed':
      'Git revision or files changed. Start again with a clean checkout.',
  'busy': 'Another test is underway. Try again later.',
  'unsupported': 'This project structure is not supported.',
  'size': 'The checkout exceeds 512 MB.',
  'invalid': 'Preview no longer valid.',
  'cancelled': 'Cancelled.',
  'timeout': 'Time limit reached.',
};

class PackageUpgrade extends StatefulWidget {
  const PackageUpgrade({
    super.key,
    this.security = false,
    required this.project,
    required this.package,
    required this.request,
  });
  final _Map project, package;
  final bool security;
  final _Request request;
  @override
  State<PackageUpgrade> createState() => _UpgradeState();
}

class _UpgradeState extends State<PackageUpgrade> {
  Timer? timer;
  _Map job = {};
  bool offline = false, busy = false;
  String? error;
  bool get running =>
      {'copy', 'upgrade', 'analyze', 'test', 'sync'}.contains(job['state']);
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> send(String action) async {
    if (busy) return;
    timer?.cancel();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = jsonDecode(
        await widget.request(
          'overview',
          jsonEncode({
            'action': action,
            if (action == 'preparePackage') ...{
              'key': widget.project['key'],
              'directory': widget.project['directory'],
              'package': widget.package['name'],
              'offline': offline,
              if (widget.security) "security": true,
            } else
              'id': job['id'],
          }),
        ),
      );
      if (!mounted) return;
      if (result['error'] != null) {
        error =
            _states[result['error']] ??
            'Order not available. Check files and assignment.';
        return;
      }
      job = result;
      if (running)
        timer = Timer(const Duration(seconds: 1), () => send('packageStatus'));
    } catch (_) {
      error = 'Interrupted connection. Check the git stand before restart.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !running && !busy,
    child: AlertDialog(
      title: Text('${widget.package["name"]} · ${widget.package["current"]}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.project['repository'], style: geist(15, weight: 700)),
          const SizedBox(height: 10),
          if (job.isEmpty) ...[
            if (widget.security)
              Text(
                context.tr(
                  "The lock file is checked before the tests and at the takeover against OSV.",
                ),
              ),
            Text(
              context.tr(
                "A temporary copy of the versioned files is updated, analyzed and tested. Tests run project code. Use only trustworthy projects. The takeover requires a second confirmation.",
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr("Use only local package cache")),
              value: offline,
              onChanged: busy ? null : (v) => setState(() => offline = v!),
            ),
          ] else ...[
            Text(context.tr(_states[job['state']] ?? 'Test not completed.')),
            if (running) const LinearProgressIndicator(color: gold),
            for (final delta in job['changes'] ?? [])
              Text(
                '${delta["name"]} · ${delta["before"] ?? "new"} → ${delta["after"] ?? "removed"}',
                style: geist(13, mono: true),
              ),
            if (job['state'] == 'ready')
              Text(
                context.tr(
                  "Apply replaces the pubspec.lock and updates the local package data offline. The preview shall apply 15 Minutes.",
                ),
              ),
          ],
          if (error != null)
            liveMessage(
              context.tr(error!),
              style: geist(14, color: context.colors.red),
            ),
        ],
      ),
      actions: [
        if (!running || error != null)
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(context.tr("Close")),
          ),
        if (job.isEmpty)
          FilledButton(
            onPressed: busy ? null : () => send('preparePackage'),
            child: Text(context.tr("Starting test")),
          ),
        if (running && job['state'] != 'sync')
          TextButton(
            onPressed: busy ? null : () => send('cancelPackage'),
            child: Text(context.tr("Cancel")),
          ),
        if (job['state'] == 'ready')
          FilledButton(
            onPressed: busy ? null : () => send('applyPackage'),
            child: Text(context.tr("Take over the lock file")),
          ),
      ],
    ),
  );
}
