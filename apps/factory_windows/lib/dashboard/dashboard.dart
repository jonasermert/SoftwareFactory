import 'appearance/appearance.dart';

import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'automation/activity.dart';
import 'projects/project_terminal.dart';
import 'quality/acceptance_panel.dart';
import 'setup/backup_panel.dart';
import 'setup/setup_check_panel.dart';
import 'setup/setup_guide.dart';
import 'projects/account.dart';

import 'package:material_ui/material_ui.dart';

import 'appearance/design.dart';
import 'appearance/window_settings.dart';
import 'platform/updates.dart';
import 'projects/checkouts.dart';
import 'quality/checks.dart';
import 'projects/project_overview.dart';
import 'quality/quality_dashboard.dart';
import 'automation/service_status.dart';
import 'setup/dependency_manager.dart';
import 'setup/security_center.dart';
import 'platform/release_manager.dart';
import 'automation/monitoring.dart';
import 'automation/automation.dart';
import 'setup/storage_panel.dart';
import 'projects/project_picker.dart';
import 'quality/history.dart';
import 'quality/pilots.dart';
import 'knowledge/knowledge.dart';
import 'quality/analytics.dart';
import 'projects/github.dart';
import 'projects/github_sync.dart';
import 'board/tasks.dart';
import 'board/work_order.dart';
import 'board/approvals.dart';
import 'platform/native_hooks.dart';

typedef Json = Map<String, dynamic>;
typedef Transport = Future<String> Function(String, String);
const tabs = [
  'Overview',
  'Projects',
  'Tasks',
  'Agents',
  'Runs',
  'GitHub',
  'Analysis',
  'Knowledge',
];
const icons = [
  Icons.dashboard_outlined,
  Icons.folder_outlined,
  Icons.view_kanban_outlined,
  Icons.hub_outlined,
  Icons.history,
  Icons.account_tree_outlined,
  Icons.bar_chart,
  Icons.menu_book_outlined,
];

void main() {
  configureRouting();
  runApp(const FactoryApp());
}

int? taskEntry(Uri uri) {
  if (uri.hasQuery || uri.hasFragment) return null;
  final match = RegExp(r'^/tasks/([1-9][0-9]{0,14})$').firstMatch(uri.path);
  return match == null ? null : int.parse(match[1]!);
}

class FactoryApp extends StatelessWidget {
  final Uri? initialUri;
  final AppearanceStore? appearanceStore;
  final Transport transport;
  final bool desktopSetup;
  final DesktopFiles? files;
  final int restarts;
  const FactoryApp({
    super.key,
    this.appearanceStore,
    this.initialUri,
    this.transport = request,
    this.desktopSetup = false,
    this.files,
    this.restarts = 0,
  });
  @override
  Widget build(BuildContext context) {
    final entry = initialUri ?? (kIsWeb ? Uri.base : Uri(path: '/'));
    final taskId = taskEntry(entry);
    return FactoryAppearance(
      store: appearanceStore,
      builder: (locale, theme) => MaterialApp(
        locale: locale,
        supportedLocales: const [Locale("en"), Locale("de")],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        theme: theme,
        title: 'Software Factory',
        // Avoid constructing the authenticated home route underneath a direct
        // public status visit, including links from the hash-based dashboard.
        onGenerateInitialRoutes: isStatusEntry(entry)
            ? (_) => [
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/status'),
                  builder: (_) => ServiceStatusPage(request: transport),
                ),
              ]
            : taskId == null
            ? null
            : (_) => [
                MaterialPageRoute<void>(
                  settings: RouteSettings(name: entry.path),
                  builder: (_) => Board(
                    transport: transport,
                    initialTask: taskId,
                    files: files,
                    desktopSetup: desktopSetup,
                    restarts: restarts,
                  ),
                ),
              ],
        routes: {
          '/status': (_) => ServiceStatusPage(request: transport),
          '/': (_) => Board(
            transport: transport,
            desktopSetup: desktopSetup,
            files: files,
            restarts: restarts,
          ),
        },
      ),
    );
  }
}

class Board extends StatefulWidget {
  final int? initialTask;
  final Transport transport;
  final bool desktopSetup;
  final DesktopFiles? files;
  final int restarts;
  const Board({
    this.initialTask,
    super.key,
    required this.transport,
    this.desktopSetup = false,
    this.files,
    this.restarts = 0,
  });
  @override
  State<Board> createState() => _BoardState();
}

class _BoardState extends State<Board> with WidgetsBindingObserver {
  int page = 0;
  int sessionEpoch = 0;
  bool githubSignIn = false;
  int? pendingTask;

  void clearSession(String next) {
    final hadSession = data != null;
    if (hadSession) {
      pendingTask = null;
      clearPrivateLocation();
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    setState(() {
      login = next;
      data = null;
      project = null;
      linkedTask = null;
      page = 0;
      projectTab = 'Repositories';
      feed.items.clear();
      conflict = false;
      error = null;
      navigationEpoch++;
      sessionEpoch++;
    });
    timer?.cancel();
  }

  void followEntry() {
    final id = pendingTask;
    if (id == null) return;
    pendingTask = null;
    // The authenticated snapshot is the only source of accessible tasks.
    final task = rows('tasks').where((row) => row['id'] == id).firstOrNull;
    if (task == null ||
        !rows('projects').any((row) => row['key'] == task['project'])) {
      clearPrivateLocation();
      return;
    }
    project = task['project'];
    page = 2;
    linkedTask = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) linkedTask = null;
    });
  }

  String projectTab = "Repositories";
  int navigationEpoch = 0;
  bool busy = false;
  String? login;
  String? error;
  Json? data;
  String? project;
  List<Json> rows(String key) => (data?[key] as List? ?? []).cast<Json>();
  List<Json> scoped(String key) =>
      rows(key)
          .where((r) => project == null || r['project'] == project)
          .toList();

  final feed = ActivityFeed();
  Timer? timer;
  int interval = 15;
  int failures = 0;
  bool visible = true;
  bool conflict = false;
  Completer<void>? active;

  @override
  void initState() {
    super.initState();
    pendingTask = widget.initialTask;
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    feed.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final next =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (next == visible) return;
    visible = next;
    if (!visible) {
      timer?.cancel();
    } else if (interval != 0 && active == null) {
      load(null, true);
    }
  }

  void schedule() {
    timer?.cancel();
    if (login != null || !visible || interval == 0 || active != null) return;
    final seconds = (interval * (1 << failures.clamp(0, 4))).clamp(1, 120);
    timer = Timer(Duration(seconds: seconds), () => load(null, true));
  }

  Future<void> load([Json? action, bool background = false]) async {
    final epoch = sessionEpoch;
    if (active != null) {
      if (action == null && login == null) return;
      await active!.future;
      if (!mounted || epoch != sessionEpoch) return;
      return load(action);
    }
    active = Completer<void>();
    timer?.cancel();
    if (!background)
      setState(() {
        busy = true;
        error = null;
        conflict = false;
      });
    try {
      var body = await widget.transport(
        action == null ? 'snapshot' : 'tasks',
        action == null ? '' : jsonEncode(action),
      );
      if (!mounted || epoch != sessionEpoch) return;
      final stale = body == 'conflict';
      if (stale) body = await widget.transport('snapshot', '');
      if (!mounted || epoch != sessionEpoch) return;
      if (body.isEmpty && data == null) throw const FormatException();
      if (body.isNotEmpty) {
        final result = jsonDecode(body) as Json;
        githubSignIn = result['signIn'] == 'github';
        if (result['error'] == 'setup' || result['error'] == 'login') {
          clearSession(result['error']);
          return;
        }
        login = null;
        for (final key in ['projects', 'agents', 'tasks', 'runs']) {
          if (result[key] is! List) throw const FormatException();
        }
        if (data != null && data?['user']?['sid'] != result['user']?['sid']) {
          clearSession('login');
          login = null;
        }
        feed.compare(data, result);
        data = result;
        followEntry();
        if (!rows('projects').any((p) => p['key'] == project)) project = null;
      }
      if (stale) conflict = true;
      final recovered = failures > 0;
      failures = 0;
      if (recovered || !background) error = null;
      if (body.isNotEmpty || recovered || stale) setState(() {});
    } catch (_) {
      if (!mounted || epoch != sessionEpoch) return;
      setState(() {
        failures++;
        error = action != null
            ? 'Amendment not confirmed. Please reload.'
            : data == null
            ? 'Server not reachable. Check the local dashboard service.'
            : 'Connection lost. Showing the last known state.';
      });
    } finally {
      active!.complete();
      active = null;
      if (mounted) {
        if (!background) setState(() => busy = false);
        schedule();
      }
    }
  }

  Future<void> openAccount() async {
    final epoch = sessionEpoch;
    bool current() => mounted && sessionEpoch == epoch && login == null;
    final projects = rows('projects');
    Future<String>? pending;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AccountScreen(
          request: (path, body) {
            if (!current()) throw StateError('Account session changed');
            return pending = widget.transport(path, body);
          },
          onSignedOut: () {
            if (current()) clearSession('login');
          },
          projects: projects,
        ),
      ),
    );
    // Back navigation can finish before the server commits a profile change.
    // Wait for that reply and for any older snapshot, then read the board once.
    if (!current()) return;
    try {
      await pending;
    } catch (_) {
      // A lost response still requires an authoritative snapshot.
    }
    if (!current()) return;
    await active?.future;
    if (current()) await load();
  }

  Future<void> openActivity() async {
    final selected = await showDialog<Notice>(
      context: context,
      builder: (ctx) => ActivityDialog(
        feed: feed,
        initialInterval: interval,
        onInterval: (seconds) {
          setState(() => interval = seconds);
          schedule();
        },
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      project = rows('projects').any((p) => p['key'] == selected.project)
          ? selected.project
          : null;
      if (selected.monitor) projectTab = "Monitoring";
      if (selected.security) projectTab = "Security";
      page = selected.monitor || selected.security
          ? 1
          : selected.run
          ? 4
          : 2;
      navigationEpoch++;
    });
  }

  void select(int value) => setState(() => page = value);
  Widget title(String value, [double size = 20]) =>
      Text(value, style: geist(size, weight: 700, spacing: -.5));
  Widget hint(String value) => Text(
    value,
    style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.55),
  );
  Widget box(Widget child, {Color? color}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: color ?? context.colors.panel,
      borderRadius: smallRadius,
      border: Border.all(color: context.colors.line),
    ),
    child: child,
  );
  Widget section(String name, List<Widget> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      title(name),
      const SizedBox(height: 14),
      if (items.isEmpty)
        box(hint(context.tr("No entries for this selection."))),
      for (final item in items)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: item),
    ],
  );
  Widget column(List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);

  int? linkedTask;

  Future<void> openIssueTask(String key, int id) async {
    if (active != null) await active!.future;
    if (!mounted || page != 5) return;
    await load();
    if (!mounted || page != 5) return;
    if (!rows('tasks').any((r) => r['id'] == id && r['project'] == key)) {
      throw const FormatException();
    }
    setState(() {
      project = key;
      linkedTask = id;
      page = 2;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => linkedTask = null);
  }

  void openApprovals() => showDialog<void>(
    context: context,
    builder: (_) => Approvals(
      request: widget.transport,
      project: project,
      account: data?['user']?['name'],
    ),
  );

  Widget tasks() => TaskPanel(
    openOrder: (task) async {
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => WorkOrder(
          task: task,
          editable:
              data?['user']?['role'] != 'viewer' && task['archived'] != true,
          agent: data?['user']?['role'] == 'admin' && task['archived'] != true,
          request: widget.transport,
        ),
      );
      if (mounted && saved == true) {
        if (active != null) await active!.future;
        if (mounted) await load();
      }
    },
    key: ValueKey(data?['user']?['sid']),
    views: data?['views'] == null ? null : rows('views'),
    setProject: (key) => setState(() => project = key),
    refreshViews: (action) async {
      await load(action);
      if (!mounted || error != null || conflict || login != null) return null;
      return rows('views');
    },
    milestones: scoped('milestones'),
    initialId: linkedTask,
    onInitialClosed: clearPrivateLocation,
    rows: scoped('tasks'),
    projects: rows('projects'),
    agents: rows('agents'),
    project: project,
    busy: busy,
    readOnly: data?['user']?['role'] == 'viewer',
    canArchive: !['developer', 'viewer'].contains(data?['user']?['role']),
    save: (payload) => load(payload),
  );

  Widget runRow(Json r) => RunCard(row: r);

  bool get folders =>
      webCheckouts ||
      widget.desktopSetup &&
          data?['user']?['role'] == 'admin' &&
          widget.files?.pickCheckout != null;

  Widget? setupGuide() {
    final guide = data?['guide'] as Json?;
    if (guide == null) return null;
    final row = rows('projects')
        .where((row) => row['key'] == guide['project'])
        .firstOrNull;
    final name = '${row?['repository'] ?? ''}'.split('/').last;
    void open(String tab) => setState(() {
      projectTab = tab;
      page = 1;
    });
    final here = page == 1 && projectTab == 'Checkouts';
    return SetupGuidePanel(
      guide: guide,
      user: '${data?['user']?['name']}',
      firstRun: data!['firstRun'],
      hasProjects: rows('projects').isNotEmpty,
      syncing: data?['syncing'] == true,
      name: name,
      onConnect: folders && !here ? () => open('Checkouts') : null,
      onSync: githubSignIn ? () => open('GitHub-Sync') : null,
      onChecks: () async {
        await showDialog<void>(
          context: context,
          builder: (_) => ChecksDialog(
            request: widget.transport,
            project: guide['project'],
            name: name,
            directory: guide['directory'],
            webHost: !widget.desktopSetup,
          ),
        );
        if (mounted) await load();
      },
      onTasks: () => setState(() {
        project = null;
        page = 2;
      }),
      onSetup: () => open('Setup'),
      onHide: () => showGuide(false),
    );
  }

  Future<void> showGuide(bool visible) async {
    try {
      final result = jsonDecode(
        await widget.transport(
          'overview',
          jsonEncode({'action': 'guide', 'hidden': !visible}),
        ),
      );
      if (result['hidden'] == visible) throw const FormatException();
    } catch (_) {
      if (mounted)
        setState(() => error = 'The setup guide could not be changed.');
      return;
    }
    if (!mounted) return;
    if (visible) setState(() => page = 0);
    await load();
  }

  Widget dashboard() {
    final runs = scoped('runs');
    final passed = runs.where((r) => r['status'] == 'passed').length;
    final open = scoped('tasks')
        .where((t) => t['state'] != 'done' && t['archived'] != true)
        .length;
    final stats = [
      (context.tr("Projects"), project == null ? rows('projects').length : 1),
      (context.tr("Runs"), runs.length),
      (context.tr("Passed"), passed),
      (context.tr("Open"), open),
    ];
    return column([
      ?setupGuide(),
      LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 790;
          final hero = column([
            label(context.tr("Software Factory  ·  Local")),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              headingLevel: 1,
              child: Text(
                context.tr("Your projects\nat a glance."),
                style: geist(
                  wide
                      ? (c.maxWidth * .061).clamp(48, 76).toDouble()
                      : (c.maxWidth * .125).clamp(32, 58).toDouble(),
                  weight: 700,
                  spacing: wide ? -3 : -1.6,
                  height: 1.02,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              runs.isEmpty
                  ? context.tr(
                      "No test runs yet. Start the first run with the Factory CLI.",
                    )
                  : context.tr("{0} of {1} test runs passed. {2}", [
                      passed,
                      runs.length,
                      open == 1
                          ? context.tr("One task is open.")
                          : context.tr("{0} tasks are open.", [open]),
                    ]),
              style: geist(
                wide ? 20 : 17,
                color: context.colors.muted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: () => select(2),
                  child: Text(context.tr("Open board")),
                ),
                OutlinedButton.icon(
                  onPressed: () => select(4),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(context.tr("All runs")),
                ),
              ],
            ),
          ]);
          final statuses = runs
              .take(3)
              .map((r) => r['status'] as String)
              .toList();
          return Row(
            children: [
              Expanded(flex: 6, child: hero),
              if (wide)
                Expanded(
                  flex: 5,
                  child: Semantics(
                    label: context.tr("Recent checks, newest first: {0}", [
                      statuses.join(", "),
                    ]),
                    child: AspectRatio(
                      aspectRatio: 1.4,
                      child: CustomPaint(painter: RunStack(statuses)),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 34),
      Container(
        decoration: BoxDecoration(
          border: Border.symmetric(
            horizontal: BorderSide(color: context.colors.line),
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 560 ? 4 : 2;
            return Wrap(
              runSpacing: 18,
              children: [
                for (final stat in stats)
                  SizedBox(
                    width: c.maxWidth / cols,
                    child: column([
                      Text(
                        '${stat.$2}',
                        style: geist(
                          28,
                          weight: 500,
                          mono: true,
                          spacing: -1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      label(stat.$1),
                    ]),
                  ),
              ],
            );
          },
        ),
      ),
      for (final plan in scoped('milestones').where((p) => p['closed'] != true))
        MilestoneProgress(plan),
      const SizedBox(height: 28),
      filters(),
      const SizedBox(height: 20),
      title(context.tr("Test history")),
      const SizedBox(height: 10),
      if (runs.isEmpty)
        hint('factory run softwarefactory')
      else ...[
        Row(
          children: [
            for (final r in runs.take(20).toList().reversed)
              Expanded(
                child: Tooltip(
                  message: '${r["project"]} · ${r["status"]}',
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: 15,
                    decoration: BoxDecoration(
                      color: r['status'] == 'passed'
                          ? context.colors.green
                          : context.colors.red,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        hint(
          context.tr(
            "Last {0} runs · newest on the right · green passed, red failed",
            [runs.length.clamp(0, 20)],
          ),
        ),
      ],
      const SizedBox(height: 26),
      section(context.tr("Recent runs"), runs.take(3).map(runRow).toList()),
    ]);
  }

  Widget filters() => ProjectPicker(
    projects: rows('projects'),
    selected: project,
    allowAll: true,
    onChanged: (key) => setState(() => project = key),
  );

  String catalogQuery = '';
  Widget catalog() {
    final all = rows('projects');
    final hits = matchingProjects(all, catalogQuery);
    return column([
      TextFormField(
        initialValue: catalogQuery,
        decoration: InputDecoration(
          labelText: context.tr("Search for repository or package"),
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (value) => setState(() => catalogQuery = value),
      ),
      const SizedBox(height: 16),
      if (data?['syncing'] == true) ...[
        hint(
          context.tr("Your Flutter projects are being loaded from GitHub …"),
        ),
        const SizedBox(height: 16),
      ],
      section(
        context.tr("Registered projects · {0} of {1}", [
          hits.length,
          all.length,
        ]),
        [
          for (final p in hits)
            box(
              column([
                title(p['repository'].toString().split('/').last, 17),
                hint(p['repository']),
                if (p["available"] == false)
                  Text(
                    context.tr("Not reachable or no Flutter destination"),
                    style: geist(13, color: context.colors.red),
                  )
                else if (p["private"] == true)
                  hint(context.tr("Private")),
                hint(
                  [
                    p['key'],
                    p['type'],
                    if (p['name'] != null) p['name'],
                    if ((p['directory'] ?? '.') != '.') p['directory'],
                  ].join(' · '),
                ),
                TextButton(
                  onPressed: () {
                    project = p['key'];
                    select(2);
                  },
                  child: Text(context.tr("View tasks →")),
                ),
              ]),
            ),
        ],
      ),
    ]);
  }

  bool get webCheckouts =>
      !widget.desktopSetup && data?['user']?['role'] == 'admin';

  Widget body() => switch (page) {
    0 => dashboard(),
    1 => column([
      Wrap(
        spacing: 10,
        children: [
          for (final name in [
            'Repositories',
            'Pilots',
            'Project overview',
            'Quality',
            if (data?["user"]?["role"] == "admin") "Monitoring",
            if (data?["user"]?["role"] == "admin") "Automation",
            if (data?["user"]?["role"] == "admin") "Packages",
            if (data?["user"]?["role"] == "admin") "Security",
            if (data?["user"]?["role"] == "admin") "Releases",
            if ((widget.desktopSetup || kIsWeb) &&
                data?["user"]?["role"] == "admin")
              "Setup",
            if ((widget.desktopSetup || kIsWeb) &&
                data?["user"]?["role"] == "admin")
              "Backups",
            if ((widget.files?.pickReport != null || kIsWeb) &&
                data?["user"]?["role"] == "admin")
              "Acceptance",
            if (githubSignIn) 'GitHub-Sync',
            if (widget.desktopSetup && data?['user']?['role'] == 'admin') ...[
              if (!githubSignIn) 'GitHub-Sync',
              if (widget.files?.pickCheckout != null) 'Checkouts',
            ],
            if (webCheckouts) 'Checkouts',
          ])
            ChoiceChip(
              label: Text(context.tr(name)),
              selected: projectTab == name,
              onSelected: (_) => setState(() => projectTab = name),
            ),
        ],
      ),
      const SizedBox(height: 16),
      if (projectTab == 'Checkouts') ?setupGuide(),
      if (projectTab == "Setup" &&
          (widget.desktopSetup || kIsWeb) &&
          data?["user"]?["role"] == "admin")
        SetupCheckPanel(
          onGuide: data?['guideHidden'] == true ? () => showGuide(true) : null,
          request: widget.transport,
          browser: browserCapabilities(),
        )
      else if (projectTab == "Backups" &&
          (widget.desktopSetup || kIsWeb) &&
          data?["user"]?["role"] == "admin")
        BackupPanel(request: widget.transport)
      else if (projectTab == "Acceptance" &&
          (widget.files?.pickReport != null || kIsWeb) &&
          data?["user"]?["role"] == "admin")
        AcceptancePanel(
          request: widget.transport,
          pick: widget.files?.pickReport,
          readBytes: webReportReader,
        )
      else if (projectTab == "Checkouts" && webCheckouts)
        CheckoutPanel(
          web: true,
          onChanged: load,
          request: widget.transport,
          pick: (context) => showDialog<String>(
            context: context,
            builder: (_) => FolderDialog(request: widget.transport),
          ),
          pickTarget: (context) => showDialog<String>(
            context: context,
            builder: (_) =>
                FolderDialog(request: widget.transport, confirm: 'Clone here'),
          ),
          projects: rows('projects'),
        )
      else if (projectTab == "Checkouts" &&
          widget.desktopSetup &&
          data?['user']?['role'] == 'admin' &&
          widget.files?.pickCheckout != null)
        CheckoutPanel(
          onChanged: load,
          request: widget.transport,
          pick: (_) => widget.files!.pickCheckout!(),
          projects: rows('projects'),
        )
      else if (projectTab == "GitHub-Sync" &&
          (githubSignIn ||
              widget.desktopSetup && data?['user']?['role'] == 'admin'))
        GithubSync(request: widget.transport, onUpdated: () => load())
      else if (projectTab == "Automation" && data?["user"]?["role"] == "admin")
        AutomationPanel(
          request: widget.transport,
          projects: rows("projects"),
          initial: project,
        )
      else if (projectTab == "Monitoring" && data?["user"]?["role"] == "admin")
        MonitoringPanel(
          pickDirectory:
              widget.files?.pickCheckout ?? widget.files?.pickDirectory,
          request: widget.transport,
          desktop: widget.desktopSetup,
          initial: project,
        )
      else if (projectTab == "Releases" && data?["user"]?["role"] == "admin")
        Material(
          type: MaterialType.transparency,
          child: ReleaseManager(
            request: widget.transport,
            desktop: widget.desktopSetup,
            initial: project,
          ),
        )
      else if (projectTab == "Security" && data?["user"]?["role"] == "admin")
        SecurityCenter(request: widget.transport)
      else if (projectTab == "Packages" && data?["user"]?["role"] == "admin")
        DependencyManager(
          request: widget.transport,
          desktop: widget.desktopSetup,
        )
      else if (projectTab == "Quality")
        QualityDashboard(
          key: ValueKey((
            data?['user']?['name'],
            data?['user']?['role'],
            rows('projects').map((p) => p['key']).join(','),
          )),
          request: widget.transport,
          desktop: widget.desktopSetup,
          navigate: (key, destination) => setState(() {
            project = key;
            page = destination;
          }),
        )
      else if (projectTab == "Project overview")
        ProjectOverview(
          request: widget.transport,
          desktop: widget.desktopSetup,
          admin: data?["user"]?["role"] == "admin",
          projects: rows("projects"),
          connect: webCheckouts
              ? () => setState(() => projectTab = 'Checkouts')
              : null,
          navigate: (key, destination) => setState(() {
            project = key;
            page = destination;
          }),
        )
      else if (projectTab == "Pilots")
        PilotPanel(
          request: widget.transport,
          role: data?['user']?['role'] ?? 'viewer',
        )
      else
        catalog(),
    ]),
    2 => tasks(),
    3 => section(context.tr("Worker definitions"), [
      for (final w in rows('agents'))
        box(
          column([
            title(w['name'], 17),
            hint('${w["role"]} · ${w["runner"]}'),
            const SizedBox(height: 6),
            Text(w['description']),
          ]),
        ),
    ]),
    5 => GithubPanel(
      openTask: openIssueTask,
      canImport: data?['user']?['role'] != 'viewer',
      desktop: widget.desktopSetup,
      projects: rows('projects'),
      initial: project,
      request: widget.transport,
    ),
    6 => AnalyticsPanel(project: project, request: widget.transport),
    7 => KnowledgePanel(
      projects: rows('projects'),
      initial: project,
      admin: data!['user']['role'] == 'admin',
      request: widget.transport,
    ),
    _ => RunHistory(rows: scoped('runs')),
  };

  @override
  Widget build(BuildContext context) {
    if (login != null)
      return LoginScreen(
        setup: login == 'setup',
        github: githubSignIn,
        desktopSetup: widget.desktopSetup,
        request: widget.transport,
        onLogin: () => load(),
      );
    return PopScope(
      canPop: page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || page == 0) return;
        setState(() {
          if (page == 1 && projectTab != 'Repositories') {
            projectTab = 'Repositories';
          } else {
            page = 0;
          }
        });
      },
      child: layout(context),
    );
  }

  Widget layout(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width >= 1200 &&
        MediaQuery.textScalerOf(context).scale(14) <= 17;
    final inset = wide ? 44.0 : 18.0;
    return Scaffold(
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: page,
              onDestinationSelected: select,
              labelBehavior: MediaQuery.sizeOf(context).width < 640
                  ? NavigationDestinationLabelBehavior.alwaysHide
                  : NavigationDestinationLabelBehavior.onlyShowSelected,
              destinations: [
                for (final (i, name) in tabs.indexed)
                  NavigationDestination(
                    icon: Icon(icons[i]),
                    label: context.tr(name),
                  ),
              ],
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1340),
            child: Container(
              decoration: BoxDecoration(
                color: context.colors.paper,
                border: Border.symmetric(
                  vertical: BorderSide(color: context.colors.line),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: context.colors.mist,
                    alignment: Alignment.center,
                    child: Wrap(
                      spacing: 10,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: context.colors.line),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            widget.desktopSetup ? 'WINDOWS' : 'WEB',
                            style: geist(
                              10,
                              mono: true,
                              weight: 600,
                              spacing: .9,
                            ),
                          ),
                        ),
                        Text(
                          failures > 0
                              ? 'Offline'
                              : interval == 0
                              ? context.tr("Paused")
                              : context.tr("Active · every {0} s", [interval]),
                          style: geist(12.5, weight: 500),
                        ),
                        const AppearanceControls(),
                        if ((widget.desktopSetup || kIsWeb) &&
                            data?['user']?['role'] == 'admin')
                          TextButton.icon(
                            icon: const Icon(Icons.terminal, size: 16),
                            label: const Text('Terminal'),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => ProjectTerminal(
                                request: widget.transport,
                                initial: project,
                              ),
                            ),
                          ),
                        if (widget.desktopSetup &&
                            widget.files != null &&
                            data?['user']?['role'] == 'admin')
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.storage_outlined, size: 16),
                            label: Text(context.tr("Data & backups")),
                            onPressed: () => showDialog<void>(
                              context: context,
                              barrierDismissible: false,
                              builder: (_) => StoragePanel(
                                request: widget.transport,
                                files: widget.files!,
                                restarts: widget.restarts,
                              ),
                            ),
                          ),
                        if (widget.desktopSetup)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.tune, size: 16),
                            label: Text(context.tr("Window and start")),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => const WindowSettings(),
                            ),
                          ),
                        if (widget.desktopSetup &&
                            data?['user']?['role'] == 'admin')
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.system_update_alt, size: 16),
                            label: const Text('Updates'),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) =>
                                  UpdatesDialog(request: widget.transport),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: inset,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      border: Border.symmetric(
                        horizontal: BorderSide(color: context.colors.line),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: gold,
                            borderRadius: smallRadius,
                          ),
                          child: const Icon(
                            Icons.layers_outlined,
                            size: 22,
                            color: ink,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'SoftwareFactory',
                            overflow: TextOverflow.ellipsis,
                            style: geist(
                              17,
                              weight: 700,
                              spacing: -.75,
                              mono: true,
                            ),
                          ),
                        ),
                        if (wide)
                          for (final (i, name) in tabs.indexed)
                            TextButton(
                              onPressed: () => select(i),
                              child: Text(
                                context.tr(name),
                                style: geist(
                                  14,
                                  weight: i == page ? 700 : 400,
                                  color: i == page
                                      ? context.colors.ink
                                      : context.colors.muted,
                                ),
                              ),
                            ),
                        if (data?['user'] != null)
                          IconButton(
                            tooltip: context.tr("My account"),
                            icon: Icon(
                              Icons.person_outline,
                              semanticLabel: data?['user']?['display'],
                            ),
                            onPressed: openAccount,
                          ),
                        ListenableBuilder(
                          listenable: feed,
                          builder: (_, _) => IconButton(
                            tooltip: context.tr("Communications"),
                            onPressed: openActivity,
                            icon: Badge.count(
                              count: feed.unread,
                              isLabelVisible: feed.unread > 0,
                              backgroundColor: gold,
                              textColor: ink,
                              child: const Icon(
                                Icons.notifications_none,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: context.tr("Refresh"),
                          onPressed: busy ? null : () => load(),
                          icon: const Icon(Icons.refresh, size: 20),
                        ),
                      ],
                    ),
                  ),
                  if (busy)
                    const LinearProgressIndicator(color: gold, minHeight: 2),
                  Expanded(
                    child: ListView(
                      key: ValueKey((page, navigationEpoch)),
                      padding: EdgeInsets.fromLTRB(
                        inset,
                        wide ? 48 : 26,
                        inset,
                        40,
                      ),
                      children: [
                        if (conflict)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: box(
                              liveMessage(
                                context.tr(
                                  "This card has since been changed. The current status has been loaded.",
                                ),
                                urgent: true,
                              ),
                            ),
                          ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: box(
                              liveMessage(
                                context.tr(error!),
                                urgent: true,
                                style: TextStyle(color: context.colors.red),
                              ),
                            ),
                          ),
                        if (data != null) ...[
                          if (page != 0) ...[
                            label('Software Factory   /   0${page + 1}'),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    headingLevel: 1,
                                    child: Text(
                                      context.tr(tabs[page]),
                                      style: geist(
                                        wide ? 56 : 36,
                                        weight: 700,
                                        spacing: -1.8,
                                      ),
                                    ),
                                  ),
                                ),
                                if (page == 2)
                                  if (wide)
                                    OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.fact_check_outlined,
                                      ),
                                      label: Text(
                                        context.tr("Approval center"),
                                      ),
                                      onPressed: openApprovals,
                                    )
                                  else
                                    IconButton(
                                      tooltip: context.tr("Approval center"),
                                      icon: const Icon(
                                        Icons.fact_check_outlined,
                                      ),
                                      onPressed: openApprovals,
                                    ),
                              ],
                            ),
                            SizedBox(height: page == 2 && !wide ? 12 : 22),
                            if (page == 2 || page == 4 || page == 6) ...[
                              filters(),
                              const SizedBox(height: 20),
                            ],
                          ],
                          body(),
                          const SizedBox(height: 32),
                          const Divider(),
                          const Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [Text("Software Factory"), StatusLink()],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
