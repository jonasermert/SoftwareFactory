import 'package:jaspr/dom.dart'
    show button, div, footer, h1, header, main_, nav, span;

import 'ui/ui.dart';
import 'appearance/appearance.dart';

import 'dart:convert';
import 'dart:async';

import 'automation/activity.dart';
import 'projects/project_terminal.dart';
import 'quality/acceptance_panel.dart';
import 'setup/backup_panel.dart';
import 'setup/setup_check_panel.dart';
import 'setup/setup_guide.dart';
import 'projects/account.dart';

import 'appearance/design.dart';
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
import 'platform/stub.dart';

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
  Icons.dashboardOutlined,
  Icons.folderOutlined,
  Icons.viewKanbanOutlined,
  Icons.hubOutlined,
  Icons.history,
  Icons.accountTreeOutlined,
  Icons.barChart,
  Icons.menuBookOutlined,
];

int? taskEntry(Uri uri) {
  if (uri.hasQuery || uri.hasFragment) return null;
  final match = RegExp(r'^/tasks/([1-9][0-9]{0,14})$').firstMatch(uri.path);
  return match == null ? null : int.parse(match[1]!);
}

/// The whole dashboard. The address decides between the board and the public
/// status page, which never starts a private session.
class FactoryApp extends StatelessComponent {
  const FactoryApp({
    super.key,
    this.appearanceStore,
    required this.initialUri,
    this.transport = request,
  });
  final Uri initialUri;
  final AppearanceStore? appearanceStore;
  final Transport transport;

  @override
  Component build(BuildContext context) {
    final taskId = taskEntry(initialUri);
    return Viewport(
      child: FactoryAppearance(
        store: appearanceStore,
        child: NoticeHost(
          child: Navigator(
            start: isStatusEntry(initialUri)
                ? '/status'
                : taskId == null
                ? '/'
                : initialUri.path,
            routes: (context, path) => path == '/status'
                ? ServiceStatusPage(request: transport)
                : Board(
                    transport: transport,
                    initialTask: path == initialUri.path ? taskId : null,
                  ),
          ),
        ),
      ),
    );
  }
}

class Board extends StatefulComponent {
  final int? initialTask;
  final Transport transport;
  const Board({this.initialTask, super.key, required this.transport});
  @override
  State<Board> createState() => _BoardState();
}

class _BoardState extends State<Board> {
  int page = 0;
  int sessionEpoch = 0;
  bool githubSignIn = false;
  int? pendingTask;

  void clearSession(String next) {
    final hadSession = data != null;
    if (hadSession) {
      pendingTask = null;
      clearPrivateLocation();
      Navigator.of(context).popToFirst();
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
    context.binding.addPostFrameCallback(() {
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
  StreamSubscription<void>? visibility;
  bool conflict = false;
  Completer<void>? active;

  @override
  void initState() {
    super.initState();
    pendingTask = component.initialTask;
    visibility = visibilityChanges().listen((_) => pageChanged());
    load();
  }

  @override
  void dispose() {
    visibility?.cancel();
    timer?.cancel();
    feed.dispose();
    super.dispose();
  }

  void pageChanged() {
    final next = pageVisible;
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
      var body = await component.transport(
        action == null ? 'snapshot' : 'tasks',
        action == null ? '' : jsonEncode(action),
      );
      if (!mounted || epoch != sessionEpoch) return;
      final stale = body == 'conflict';
      if (stale) body = await component.transport('snapshot', '');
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
      (_) => AccountScreen(
        request: (path, body) {
          if (!current()) throw StateError('Account session changed');
          return pending = component.transport(path, body);
        },
        onSignedOut: () {
          if (current()) clearSession('login');
        },
        projects: projects,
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
  Component title(String value, [double size = 20]) =>
      Text(value, style: geist(size, weight: 700, spacing: -.5));
  Component hint(String value) => Text(
    value,
    style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.55),
  );
  Component box(Component child, {Color? color}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: color ?? context.colors.panel,
      borderRadius: smallRadius,
      border: Border.all(color: context.colors.line),
    ),
    child: child,
  );
  Component section(String name, List<Component> items) => Column(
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
  Component column(List<Component> children) =>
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
    context.binding.addPostFrameCallback(() => linkedTask = null);
  }

  void openApprovals() => showDialog<void>(
    context: context,
    builder: (_) => Approvals(
      request: component.transport,
      project: project,
      account: data?['user']?['name'],
    ),
  );

  Component tasks() => TaskPanel(
    openOrder: (task) async {
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => WorkOrder(
          task: task,
          editable:
              data?['user']?['role'] != 'viewer' && task['archived'] != true,
          agent: data?['user']?['role'] == 'admin' && task['archived'] != true,
          request: component.transport,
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

  Component runRow(Json r) => RunCard(row: r);

  Component? setupGuide() {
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
      onConnect: admin && !here ? () => open('Checkouts') : null,
      onSync: githubSignIn ? () => open('GitHub-Sync') : null,
      onChecks: () async {
        await showDialog<void>(
          context: context,
          builder: (_) => ChecksDialog(
            request: component.transport,
            project: guide['project'],
            name: name,
            directory: guide['directory'],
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
        await component.transport(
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

  Component dashboard() {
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
                  icon: const Icon(Icons.arrowForward, size: 18),
                  label: Text(context.tr("All runs")),
                  iconAtEnd: true,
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
                  child: RunStack(
                    statuses,
                    label: context.tr("Recent checks, newest first: {0}", [
                      statuses.join(", "),
                    ]),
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

  Component filters() => ProjectPicker(
    projects: rows('projects'),
    selected: project,
    allowAll: true,
    onChanged: (key) => setState(() => project = key),
  );

  String catalogQuery = '';
  Component catalog() {
    final all = rows('projects');
    final hits = matchingProjects(all, catalogQuery);
    return column([
      TextField(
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

  bool get admin => data?['user']?['role'] == 'admin';

  Component projectPage() => switch (projectTab) {
    'Setup' when admin => SetupCheckPanel(
      onGuide: data?['guideHidden'] == true ? () => showGuide(true) : null,
      request: component.transport,
      browser: browserCapabilities(),
    ),
    'Backups' when admin => BackupPanel(request: component.transport),
    'Acceptance' when admin => AcceptancePanel(
      request: component.transport,
      readBytes: webReportReader,
    ),
    'Checkouts' when admin => CheckoutPanel(
      onChanged: load,
      request: component.transport,
      pick: (context) => showDialog<String>(
        context: context,
        builder: (_) => FolderDialog(request: component.transport),
      ),
      pickTarget: (context) => showDialog<String>(
        context: context,
        builder: (_) =>
            FolderDialog(request: component.transport, confirm: 'Clone here'),
      ),
      projects: rows('projects'),
    ),
    'GitHub-Sync' when githubSignIn => GithubSync(
      request: component.transport,
      onUpdated: () => load(),
    ),
    'Automation' when admin => AutomationPanel(
      request: component.transport,
      projects: rows('projects'),
      initial: project,
    ),
    'Monitoring' when admin => MonitoringPanel(
      request: component.transport,
      initial: project,
    ),
    'Releases' when admin => ReleaseManager(
      request: component.transport,
      initial: project,
    ),
    'Security' when admin => SecurityCenter(request: component.transport),
    'Packages' when admin => DependencyManager(request: component.transport),
    'Quality' => QualityDashboard(
      key: ValueKey((
        data?['user']?['name'],
        data?['user']?['role'],
        rows('projects').map((p) => p['key']).join(','),
      )),
      request: component.transport,
      navigate: open,
    ),
    'Project overview' => ProjectOverview(
      request: component.transport,
      admin: admin,
      projects: rows('projects'),
      connect: admin ? () => setState(() => projectTab = 'Checkouts') : null,
      navigate: open,
    ),
    'Pilots' => PilotPanel(
      request: component.transport,
      role: data?['user']?['role'] ?? 'viewer',
    ),
    _ => catalog(),
  };

  void open(String key, int destination) => setState(() {
    project = key;
    page = destination;
  });

  Component body() => switch (page) {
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
            if (admin) ...[
              'Monitoring',
              'Automation',
              'Packages',
              'Security',
              'Releases',
              'Setup',
              'Backups',
              'Acceptance',
            ],
            if (githubSignIn) 'GitHub-Sync',
            if (admin) 'Checkouts',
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
      projectPage(),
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
      projects: rows('projects'),
      initial: project,
      request: component.transport,
    ),
    6 => AnalyticsPanel(project: project, request: component.transport),
    7 => KnowledgePanel(
      projects: rows('projects'),
      initial: project,
      admin: data!['user']['role'] == 'admin',
      request: component.transport,
    ),
    _ => RunHistory(rows: scoped('runs')),
  };

  @override
  Component build(BuildContext context) {
    if (login != null)
      return LoginScreen(
        setup: login == 'setup',
        github: githubSignIn,
        request: component.transport,
        onLogin: () => load(),
      );
    return PopScope(
      canPop: page == 0,
      onRefused: () {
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

  Component layout(BuildContext context) {
    final wide = Viewport.widthOf(context) >= 1200 && textScale() <= 1.2;
    return div(classes: 'shell', [
      div(classes: 'frame', [
        _statusBar(context),
        header(classes: 'masthead', [
          div(classes: 'logo', const [Icon(Icons.layersOutlined, size: 22)]),
          div(classes: 'wordmark', [Component.text('SoftwareFactory')]),
          if (wide) _navigation(context, symbols: false),
          if (data?['user'] != null)
            IconButton(
              tooltip: context.tr("My account"),
              icon: Icon(
                Icons.personOutline,
                semanticLabel: data?['user']?['display'],
              ),
              onPressed: openAccount,
            ),
          ListenableBuilder(
            listenable: feed,
            builder: (context) => IconButton(
              tooltip: [
                context.tr("Communications"),
                if (feed.unread > 0) feed.unread,
              ].join(' '),
              onPressed: openActivity,
              icon: CountBadge(
                count: feed.unread,
                child: const Icon(Icons.notificationsNone, size: 22),
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr("Refresh"),
            onPressed: busy ? null : () => load(),
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ]),
        if (busy) const LinearProgressIndicator(minHeight: 2),
        main_(key: ValueKey((page, navigationEpoch)), classes: 'content', [
          if (conflict)
            _message(
              context.tr(
                "This card has since been changed. The current status has been loaded.",
              ),
            ),
          if (error != null)
            _message(
              context.tr(error!),
              style: TextStyle(color: context.colors.red),
            ),
          if (data != null) ...[
            if (page != 0) ...[
              label('Software Factory   /   0${page + 1}'),
              Row(
                children: [
                  Expanded(
                    child: h1(classes: 'page-title', [
                      Component.text(context.tr(tabs[page])),
                    ]),
                  ),
                  if (page == 2)
                    if (wide)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.factCheckOutlined),
                        label: Text(context.tr("Approval center")),
                        onPressed: openApprovals,
                      )
                    else
                      IconButton(
                        tooltip: context.tr("Approval center"),
                        icon: const Icon(Icons.factCheckOutlined),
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
            footer(classes: 'foot', const [
              Text("Software Factory"),
              StatusLink(),
            ]),
          ],
        ]),
      ]),
      if (!wide) _navigation(context, symbols: true),
    ]);
  }

  Component _message(String text, {TextStyle? style}) => div(
    classes: 'message',
    [box(liveMessage(text, urgent: true, style: style))],
  );

  Component _statusBar(BuildContext context) => div(classes: 'status-bar', [
    span(classes: 'host', [Component.text('WEB')]),
    Text(
      failures > 0
          ? 'Offline'
          : interval == 0
          ? context.tr("Paused")
          : context.tr("Active · every {0} s", [interval]),
      style: geist(12.5, weight: 500),
    ),
    const AppearanceControls(),
    if (admin)
      TextButton.icon(
        icon: const Icon(Icons.terminal, size: 16),
        label: const Text('Terminal'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) =>
              ProjectTerminal(request: component.transport, initial: project),
        ),
      ),
  ]);

  Component _navigation(BuildContext context, {required bool symbols}) => nav(
    classes: symbols ? 'tabs bottom' : 'tabs',
    attributes: {'aria-label': context.tr('Areas')},
    [
      for (final (i, name) in tabs.indexed)
        button(
          classes: i == page ? 'selected' : null,
          attributes: {
            'type': 'button',
            'title': context.tr(name),
            if (i == page) 'aria-current': 'page',
          },
          onClick: () => select(i),
          [
            if (symbols) span(classes: 'symbol', [Icon(icons[i])]),
            span(classes: 'name', [Component.text(context.tr(name))]),
          ],
        ),
    ],
  );
}
