import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import 'native_hooks.dart' show downloadBuild;

typedef _Map = Map<String, dynamic>;
const _targets = {
  'web': 'Web · ZIP',
  'apk': 'Android · APK',
  'windows': 'Windows x64 · ZIP',
  'package': 'Flutter package · Sources',
};
const _steps = {
  'copy': 'Copying files',
  'syncLock': 'Checking local package cache',
  'releaseGet': 'Dissolve dependencies',
  'packageGet': 'Resolve packet dependencies',
  'packageGetOffline': 'Use the Package Cache',
  'analyze': 'Flutter analysis',
  'coverage': 'Testing with line coverage',
  'releaseWeb': 'Web build',
  'releaseApk': 'Android-Build',
  'releaseWindows': 'Windows-Build',
  'packing': 'Archives and SHA-256 Create',
  'ready': 'Ready for release',
  'github': 'Check GitHub account and commit',
  'draft': 'Create a Draft on GitHub',
  'upload': 'Upload artifact',
  'tagging': 'Create a Git Tag',
  'publishing': 'Released',
  'published': 'Published',
  'failed': 'Build stopped',
  'publishFailed': 'Publication not confirmed',
};
const _errors = {
  'dirty': 'Working copy not clean. Secure changes and commit.',
  'version': 'Stable version X.Y.Z or X.Y.Z+N in pubspec.yaml required.',
  'noChanges': 'No new commits since the last release day.',
  'origin': 'Check repository or GitHub permissions.',
  'lockfile': 'For app builds, pubspec.lock must be versioned.',
  'changed': 'The status of the project has changed. Reloading planning and rebuilding.',
  'approval': 'Please check release, destination and checksum.',
  'busy': 'A test or build is already running.',
  'invalid': 'Order no longer available. Please reload.',
  'cancelled': 'Cancelled.',
  'missing': 'Project or commit not found. Check GitHub access and push.',
  'notEnabled': 'Project on the web server about FACTORY_GITHUB freigeben.',
  'sdk': 'Check Flutter in the PATH of the executing computer.',
  'failed': 'The Order Failed. Check dependencies, tests and target platform.',
  'artifact': 'Artifact missing, changed or too large.',
  'tagExists': 'The Git tag already exists and remains unchanged.',
  'draftMismatch': 'GitHub Draft or Checksum Does Not Match Release.',
  'session': 'Admin session expired.',
  'network':
      'Check GitHub connection. Check the remote stand before another attempt.',
  'cli': 'GitHub CLI and Check Registration.',
  'login': 'Sign in to GitHub.',
  'notPushed': 'The commit is not available on GitHub.',
  'timeout': 'Time limit reached.',
};
const _checks = {
  'notes': 'Changelog and migration checked',
  'artifact': 'Artifact and checksum checked',
  'approval': 'Release granted for this repository and this version',
};

class ReleaseManager extends StatefulWidget {
  const ReleaseManager({
    super.key,
    required this.request,
    required this.desktop,
    this.initial,
  });
  final Future<String> Function(String, String) request;
  final bool desktop;
  final String? initial;
  @override
  State<ReleaseManager> createState() => _ReleaseManagerState();
}

class _ReleaseManagerState extends State<ReleaseManager> {
  List<_Map> projects = [], history = [];
  _Map? plan, job;
  String? keyName, target, error;
  bool busy = false, tools = false, offline = false;
  final checks = <String>{};
  final notes = TextEditingController();
  Timer? timer;
  String? get state => job?['state'];
  bool get running =>
      job != null &&
      !{'ready', 'failed', 'publishFailed', 'published'}.contains(state);
  bool get remote =>
      {'github', 'draft', 'upload', 'tagging', 'publishing'}.contains(state);
  bool get same {
    final current = plan;
    final build = job;
    if (current == null || build == null || current['key'] != keyName) {
      return false;
    }
    for (final field in ['key', 'repository', 'tag', 'head', 'fingerprint']) {
      final value = current[field];
      if (value is! String || value.isEmpty || value != build[field]) {
        return false;
      }
    }
    return true;
  }

  bool validArtifact(_Map row) {
    final id = row['id'];
    final digest = row['sha256'];
    final file = row['file'];
    return id is String &&
        RegExp(r'^[a-f0-9]{32}$').hasMatch(id) &&
        digest is String &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) &&
        file is String &&
        file.trim().isNotEmpty;
  }

  bool get ready =>
      tools &&
      error == null &&
      state == 'ready' &&
      same &&
      target != null &&
      target == job!['target'] &&
      validArtifact(job!);

  @override
  void initState() {
    super.initState();
    send('releaseList');
  }

  @override
  void dispose() {
    timer?.cancel();
    notes.dispose();
    super.dispose();
  }

  Future<_Map> call(String action, [_Map? args]) async {
    final data = jsonDecode(
      await widget.request(
        'overview',
        jsonEncode({
          'action': action,
          if (keyName != null) 'key': keyName,
          ...?args,
        }),
      ),
    ) as _Map;
    if (data['error'] != null)
      throw _errors[data['error']] ??
          'Order not available. Check checkout and registration.';
    return data;
  }

  Future<void> send(String action, [_Map? args]) async {
    if (busy) return;
    timer?.cancel();
    setState(() {
      busy = true;
      // Even if a refresh or submission fails, never reuse earlier checks.
      checks.clear();
      error = null;
    });
    try {
      if (action == 'releaseList') {
        final result = await call(action);
        if (!mounted) return;
        projects = (result['projects'] as List).cast<_Map>();
        tools = result['tools'] == true;
        if (projects.isEmpty) return;
        final initial = result['active'] ?? widget.initial;
        keyName = projects.any((r) => r['key'] == initial)
            ? initial
            : projects.first['key'];
        action = 'releasePlan';
      }
      final result = await call(action, args);
      if (!mounted) return;
      if (action == 'releasePlan') {
        plan = result['plan'];
        job = result['job'];
        history = (result['history'] as List).cast<_Map>();
        notes.text = plan?['notes'] ?? '';
        final targets = plan?['targets'] as List? ?? const [];
        target = same && targets.contains(job!['target'])
            ? job!['target']
            : targets.firstOrNull;
        if (result['issue'] != null)
          error =
              _errors[result['issue']] ??
              'Checking the project and version status.';
      } else if (action == 'releaseVersion') {
        plan = null;
        job = null;
        error = 'pubspec.yaml aktualisiert. Check for change, commit and push to GitHub. Then reload.';
      } else {
        job = result['job'];
        if (!running && job != null) {
          history = [
            job!,
            ...history.where((r) => r['id'] != job!['id']),
          ].take(15).toList();
        }
      }
      if (running)
        timer = Timer(
          const Duration(seconds: 1),
          () => send('releaseStatus', {'id': job!['id']}),
        );
    } catch (e) {
      if (mounted)
        error = e is String
            ? e
            : 'Request failed. Reload stand and check GitHub before restart.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirm(String action) async {
    final p = plan!;
    final publishing = action == 'releasePublish';
    final version = action == 'releaseVersion';
    final phrase = '${p["repository"]}@${p["tag"]}';
    var entered = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(
            publishing
                ? context.tr("Publishing on GitHub?")
                : version
                ? context.tr("Take over the version?")
                : context.tr("Starting the release build?"),
          ),
          scrollable: true,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              copyableText(phrase, style: geist(15, weight: 700)),
              copyableText(p['head'], style: geist(12, mono: true)),
              const SizedBox(height: 12),
              if (publishing) ...[
                Text(
                  context.tr(
                    "The factory loads {0} and upload the changelog, create the tag and publish the release. The day can trigger GitHub Actions.",
                    [job!["file"]],
                  ),
                ),
                copyableText(job!['sha256'], style: geist(12, mono: true)),
                const SizedBox(height: 12),
                ExcludeSemantics(
                  child: Text(
                    context.tr("Enter Repository@Tag exactly for release."),
                  ),
                ),
                Semantics(
                  label: context.tr(
                    "Enter Repository@Tag exactly for release.",
                  ),
                  child: TextField(
                    autofocus: true,
                    onChanged: (v) => refresh(() => entered = v),
                  ),
                ),
              ] else if (version)
                Text(
                  context.tr(
                    "The factory only changes the version line in pubspec.yaml of {0} on {1}. The commit stays with you.",
                    [p["version"], p["suggested"]],
                  ),
                )
              else
                Text(
                  context.tr(
                    "{0} · The factory runs package resolution, analysis, testing and build in a temporary copy. Only for trustworthy projects. The build does not publish anything.",
                    [context.tr((_targets[target]).toString())],
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr("Cancel")),
            ),
            FilledButton(
              onPressed: publishing && entered != phrase
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(
                publishing
                    ? context.tr("Publishing now")
                    : version
                    ? context.tr("Write version")
                    : context.tr("Starting the build"),
              ),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await send(action, {
      'fingerprint': p['fingerprint'],
      if (publishing) ...{
        'confirm': entered,
        'checks': _checks.keys.toList(),
        'id': job!['id'],
        'sha256': job!['sha256'],
        'notes': notes.text,
      } else if (!version) ...{
        'target': target,
        'offline': offline,
      },
    });
  }

  Widget artifact(_Map row) {
    if (!validArtifact(row)) {
      return liveMessage(
        context.tr(_errors['artifact']!),
        style: geist(14, color: context.colors.red),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        copyableText('${row["file"]} · ${row["size"]} Bytes'),
        copyableText(
          'SHA-256 · ${row["sha256"]}',
          style: geist(12, mono: true),
        ),
        if (widget.desktop)
          copyableText(
            row['path'] ??
                context.tr("Profile folders · release-builds/{0}/{1}", [
                  row["id"],
                  row["file"],
                ]),
          )
        else
          OutlinedButton.icon(
            onPressed: () => downloadBuild(row['id']),
            icon: const Icon(Icons.download),
            label: Text(context.tr("Download build")),
          ),
      ],
    );
  }

  Widget progress(_Map j) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.colors.panel,
      borderRadius: smallRadius,
      border: Border.all(color: context.colors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${context.tr((_steps[state] ?? state).toString())} · ${j["tag"]} · ${context.tr((_targets[j["target"]]).toString())}',
          style: geist(16, weight: 700),
        ),
        if (running) const LinearProgressIndicator(color: gold),
        const SizedBox(height: 8),
        for (final step in j['passed'] ?? [])
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: gold, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(context.tr(_steps[step] ?? step))),
              ],
            ),
          ),
        if (j['coverage'] != null)
          Text(context.tr("Line cover · {0} %", [j["coverage"]["percent"]])),
        if (j['error'] != null)
          Text(
            '${context.tr((_steps[j["step"]] ?? "").toString())} · ${context.tr((_errors[j["error"]] ?? j["error"]).toString())}',
            style: geist(14, color: context.colors.red),
          ),
        if (state == 'publishFailed')
          Text(
            context.tr(
              "Check GitHub for draft, date and release before a new attempt. {0}",
              [
                j["draftId"] == null
                    ? ""
                    : context.tr("Draft #{0}", [j["draftId"]]),
              ],
            ),
          ),
        if (j['file'] != null || state == 'ready') artifact(j),
        if (state == 'ready' && !same && error == null)
          liveMessage(
            context.tr(_errors['changed']!),
            style: geist(14, color: context.colors.red),
          ),
        if (j['url'] != null) copyableText(j['url']),
        if (running && !remote)
          TextButton(
            onPressed: busy
                ? null
                : () => send('releaseCancel', {'id': j['id']}),
            child: Text(context.tr("Cancel the build")),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final locked = busy || running;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr("Release Manager"),
                style: geist(24, weight: 700),
              ),
            ),
            IconButton(
              tooltip: context.tr("Reload the release"),
              onPressed: busy
                  ? null
                  : () => send(keyName == null ? 'releaseList' : 'releasePlan'),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (busy && job == null) const LinearProgressIndicator(color: gold),
        if (projects.isEmpty && !busy && error == null)
          Text(context.tr("Please assign a Flutter checkout first.")),
        if (projects.isNotEmpty)
          DropdownButton<String>(
            isExpanded: true,
            value: keyName,
            items: [
              for (final project in projects)
                DropdownMenuItem(
                  value: project['key'],
                  child: Text(
                    project['repository'],
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: locked
                ? null
                : (v) {
                    if (v == null) return;
                    setState(() {
                      keyName = v;
                      plan = null;
                      job = null;
                      history = [];
                      checks.clear();
                    });
                    send('releasePlan');
                  },
          ),
        if (error != null)
          liveMessage(
            context.tr(error!),
            style: geist(14, color: context.colors.red),
          ),
        if (p != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.colors.ink,
              borderRadius: smallRadius,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p['tag'], style: geist(27, weight: 700, color: gold)),
                Text(
                  'Manifest ${p["version"]} · Basis ${p["base"] ?? "Erstes Release"} · ${p["changes"]} Commits',
                  style: geist(14, color: context.colors.paper),
                ),
                copyableText(
                  '${p["branch"]} · ${p["head"]}',
                  style: geist(12, mono: true, color: context.colors.paper),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (p['version'] != p['suggested'])
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: !tools || locked
                    ? null
                    : () => confirm('releaseVersion'),
                child: Text(
                  context.tr("Prepare version {0}", [p["suggested"]]),
                ),
              ),
            ),
          TextField(
            controller: notes,
            readOnly: locked || state == 'published',
            minLines: 4,
            maxLines: 10,
            maxLength: 12000,
            onChanged: (_) => setState(() => checks.clear()),
            decoration: const InputDecoration(
              labelText: 'Changelog · Markdown',
              border: OutlineInputBorder(),
            ),
          ),
          if (!tools)
            Text(context.tr("Local tools are deactivated."))
          else if ((p['targets'] as List).isEmpty)
            Text(context.tr("No supported build target on this machine."))
          else if (p['version'] == p['suggested']) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final k in p['targets'])
                  ChoiceChip(
                    label: Text(context.tr(_targets[k]!)),
                    selected: target == k,
                    onSelected: locked
                        ? null
                        : (_) => setState(() {
                            target = k;
                            checks.clear();
                          }),
                  ),
              ],
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.tr("Packet resolution only from the local cache"),
              ),
              value: offline,
              onChanged: locked ? null : (v) => setState(() => offline = v!),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: locked ? null : () => confirm('releaseBuild'),
                icon: const Icon(Icons.build_outlined),
                label: Text(context.tr("Prepare build")),
              ),
            ),
          ],
        ],
        if (job != null) ...[const SizedBox(height: 12), progress(job!)],
        if (ready) ...[
          const SizedBox(height: 16),
          label(context.tr("Release checklist")),
          for (final entry in _checks.entries)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: checks.contains(entry.key),
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      if (v == true) {
                        checks.add(entry.key);
                      } else {
                        checks.remove(entry.key);
                      }
                    }),
              title: Text(context.tr(entry.value)),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: const Icon(Icons.publish),
              onPressed:
                  busy ||
                      checks.length != _checks.length ||
                      notes.text.trim().isEmpty
                  ? null
                  : () => confirm('releasePublish'),
              label: Text(context.tr("Approve GitHub release")),
            ),
          ),
        ],
        if (history.isNotEmpty) ...[
          const SizedBox(height: 22),
          label(context.tr("Build history")),
          for (final row in history)
            ExpansionTile(
              title: Text(
                '${row["tag"]} · ${context.tr((_targets[row["target"]]).toString())}',
              ),
              subtitle: Text(
                '${row["created"].toString().substring(0, 16)} UTC · ${context.tr((_steps[row["state"]] ?? row["state"]).toString())}',
              ),
              children: [
                copyableText(row['head']),
                if (row['file'] != null) artifact(row),
                if (row['url'] != null) copyableText(row['url']),
              ],
            ),
        ],
      ],
    );
  }
}
