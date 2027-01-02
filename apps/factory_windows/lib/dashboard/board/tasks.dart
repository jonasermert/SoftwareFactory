import 'dart:convert';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart' show openGithub;
part 'task_editor.dart';
part 'milestones.dart';
part 'board_views.dart';

typedef _Row = Map<String, dynamic>;
const _states = {'todo': 'Open', 'doing': 'In work', 'done': 'Done'};
const _priorities = {
  'low': 'Low',
  'normal': 'Normal',
  'high': 'High',
  'critical': 'Critical',
};
_Row _ref(_Row t) => {'id': t['id'], 'revision': t['revision']};
bool _late(_Row t) =>
    t['state'] != 'done' &&
    t['archived'] != true &&
    (t['due'] ?? '') != '' &&
    (t['due'] as String).compareTo(
          DateTime.now().toIso8601String().substring(0, 10),
        ) <
        0;

Widget _select(
  String value,
  Map<String, String> labels,
  ValueChanged<String>? change,
) => DropdownButton<String>(
  isExpanded: true,
  value: value,
  items: [
    for (final e in labels.entries)
      DropdownMenuItem(
        value: e.key,
        child: Text(
          e.value,
          overflow: TextOverflow.ellipsis,
          style: geist(14, weight: 550),
        ),
      ),
  ],
  onChanged: change == null ? null : (v) => change(v!),
);

List<Widget> _dependencyInfo(BuildContext context, _Row row, List<_Row> rows) {
  final ids = (row['dependsOn'] as List? ?? []).cast<int>();
  final pending = (row['blockers'] as List? ?? []).cast<int>();
  final names = {
    if (pending.isNotEmpty)
      for (final r in rows)
        if (ids.contains(r['id'])) r['id']: r['title'],
  };
  return [
    if (pending.isNotEmpty)
      Text(
        context.tr("Blocked · Wait for {0}", [
          pending.map((id) => '#$id ${names[id]}').join(', '),
        ]),
        style: geist(14, color: gold, weight: 650),
      )
    else if (ids.isNotEmpty)
      Text(
        context.tr("Conditions met · {0}", [ids.map((i) => '#$i').join(', ')]),
        style: geist(13, color: context.colors.muted),
      ),
    if (row['archiveLocked'] == true)
      Text(
        context.tr("Archiving blocked · Condition for {0}", [
          (row["successors"] as List).map((i) => '#$i').join(', '),
        ]),
        style: geist(13, color: context.colors.muted),
      ),
  ];
}

Widget _issueSource(BuildContext context, _Row issue) {
  final repo = issue['repository'];
  final number = issue['number'];
  final fetched = DateTime.parse(issue['fetchedAt']).toLocal();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton(
        onPressed: () => openGithub('https://github.com/$repo/issues/$number'),
        child: Text(context.tr("Source · {0} #{1} ↗", [repo, number])),
      ),
      Text(
        context.tr("Last call · {0}{1}", [
          fetched,
          issue["stale"] == true ? context.tr(" · Stale") : "",
        ]),
        style: geist(13, color: context.colors.muted),
      ),
    ],
  );
}

class TaskPanel extends StatefulWidget {
  const TaskPanel({
    super.key,
    required this.rows,
    required this.projects,
    required this.agents,
    required this.project,
    required this.busy,
    this.initialId,
    this.onInitialClosed,
    this.openOrder,
    this.milestones,
    this.views,
    this.setProject,
    this.refreshViews,
    this.readOnly = false,
    this.canArchive = true,
    required this.save,
  });
  final List<_Row> rows, projects, agents;
  final int? initialId;
  final VoidCallback? onInitialClosed;
  final Future<void> Function(_Row)? openOrder;
  final List<_Row>? milestones, views;
  final ValueChanged<String?>? setProject;
  final Future<List<_Row>?> Function(_Row)? refreshViews;
  final String? project;
  final bool busy, readOnly, canArchive;
  final Future<void> Function(_Row) save;
  @override
  State<TaskPanel> createState() => _TaskPanelState();
}

class _TaskPanelState extends State<TaskPanel> {
  TaskPanel get taskWidget => widget;
  void updateView(VoidCallback callback) => setState(callback);
  @override
  void initState() {
    super.initState();
    if (widget.initialId == null) {
      final first = widget.views
          ?.where((v) => v['startup'] == true)
          .firstOrNull;
      if (first != null &&
          widget.project == null &&
          widget.refreshViews != null) {
        openingView = first['id'];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) changeView('openView', first);
        });
      }
      return;
    }
    final task = widget.rows
        .where((row) => row['id'] == widget.initialId)
        .firstOrNull;
    if (task == null) return;
    archive = task['archived'] == true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        edit(task: task, discussion: archive || widget.readOnly).whenComplete(
          () {
            if (mounted) widget.onInitialClosed?.call();
          },
        );
      }
    });
  }

  final searchInput = TextEditingController(),
      nameInput = TextEditingController();
  String agent = '', sort = 'newest', feedback = '';
  int? selectedView, openingView;
  String? openedName;
  _Row? openedFilters;
  bool pendingView = false;
  @override
  void dispose() {
    searchInput.dispose();
    nameInput.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TaskPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.project != oldWidget.project &&
        planFilter != 'backlog' &&
        !(widget.milestones ?? []).any((p) => p['id'].toString() == planFilter))
      planFilter = '';
  }

  String planFilter = '';
  String query = '', priority = '';
  bool overdue = false, archive = false, onlyBlocked = false;
  Future<void> edit({_Row? task, _Row? parent, bool discussion = false}) async {
    final payload = await showDialog<_Row>(
      context: context,
      builder: (_) => _Editor(
        panel: widget,
        task: task,
        parent: parent,
        discussion: discussion,
      ),
    );
    if (mounted && payload != null) await widget.save(payload);
  }

  void patch(_Row t, _Row fields) => widget.save({..._ref(t), 'patch': fields});
  void move(_Row t, String state) {
    if (widget.readOnly || (t['blocked'] == true && state != 'todo')) return;
    if (state != t['state']) patch(t, {'state': state});
  }

  bool matches(_Row t) =>
      (t['archived'] == true) == archive &&
      (planFilter.isEmpty ||
          (planFilter == 'backlog'
              ? t['milestone'] == null
              : t['milestone'].toString() == planFilter)) &&
      (agent.isEmpty || agent == t['agent']) &&
      (!onlyBlocked || t["blocked"] == true) &&
      (!overdue || _late(t)) &&
      (priority == '' || priority == (t['priority'] ?? 'normal')) &&
      [
        t['title'],
        t['description'] ?? '',
        t['category'] ?? '',
        t['agent'] ?? '',
        ...?(t['labels'] as List?),
      ].join(' ').toLowerCase().contains(query);

  @override
  Widget build(BuildContext context) {
    // Never paint the unfiltered board while validating a saved scope.
    final opening = openingView;
    if (opening != null) {
      if (pendingView || feedback.isEmpty)
        return const LinearProgressIndicator();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          liveMessage(context.tr(feedback), urgent: true),
          Wrap(
            children: [
              TextButton(
                onPressed: widget.busy
                    ? null
                    : () => changeView('openView', {'id': opening}),
                child: Text(context.tr('Retry')),
              ),
              TextButton(
                onPressed: widget.busy ? null : () => applyView(),
                child: Text(context.tr('Reset')),
              ),
            ],
          ),
        ],
      );
    }
    final reason = viewReason;
    if (reason != null)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.views != null) viewControls(),
          liveMessage(context.tr(reason), urgent: true),
          if (viewChanged)
            TextButton(
              onPressed:
                  pendingView || widget.busy || widget.refreshViews == null
                  ? null
                  : () => changeView('openView', activeView),
              child: Text(context.tr('Retry')),
            ),
          if (widget.views == null)
            TextButton(
              onPressed: widget.busy ? null : () => applyView(),
              child: Text(context.tr('Reset')),
            ),
        ],
      );
    final visible = widget.rows.where(matches).toList()..sort(compareTasks);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.views != null) viewControls(),
        if (selectedView != null && visible.isEmpty)
          Text(context.tr("No tasks for this view. Change or Reset Filters.")),
        if (widget.milestones != null &&
            (!widget.readOnly || widget.milestones!.isNotEmpty))
          _Planning(
            widget,
            planFilter,
            (value) => setState(() => planFilter = value),
          ),
        Wrap(
          spacing: 14,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 220,
              child: TextField(
                controller: searchInput,
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: context.tr("Search cards"),
                ),
                onChanged: (v) =>
                    setState(() => query = v.trim().toLowerCase()),
              ),
            ),
            SizedBox(
              width: 148,
              child: _select(priority, {
                '': context.tr('All priorities'),
                for (final e in _priorities.entries) e.key: context.tr(e.value),
              }, (v) => setState(() => priority = v)),
            ),
            FilterChip(
              label: Text(context.tr("Overdue")),
              selected: overdue,
              onSelected: archive ? null : (v) => setState(() => overdue = v),
            ),
            FilterChip(
              label: Text(context.tr("Blocked")),
              selected: onlyBlocked,
              onSelected: (v) => setState(() => onlyBlocked = v),
            ),
            FilterChip(
              label: Text(context.tr("Archive")),
              selected: archive,
              onSelected: (v) => setState(() {
                archive = v;
                overdue = false;
              }),
            ),
            if (!archive && !widget.readOnly)
              FilledButton.icon(
                onPressed: widget.busy || widget.projects.isEmpty
                    ? null
                    : () => edit(),
                icon: const Icon(Icons.add),
                label: Text(context.tr("New task")),
              ),
          ],
        ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (_, c) {
            final wide = c.maxWidth >= 760;
            return Wrap(
              spacing: 16,
              runSpacing: 18,
              children: [
                for (final e in _states.entries)
                  SizedBox(
                    width: wide ? (c.maxWidth - 32) / 3 : c.maxWidth,
                    child: lane(
                      e,
                      visible.where((t) => t['state'] == e.key).toList(),
                      wide,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget lane(MapEntry<String, String> state, List<_Row> cards, bool wide) =>
      DragTarget<_Row>(
        key: ValueKey('lane-${state.key}'),
        onWillAcceptWithDetails: (d) =>
            !widget.busy &&
            !widget.readOnly &&
            !archive &&
            d.data['state'] != state.key &&
            (d.data['blocked'] != true || state.key == 'todo'),
        onAcceptWithDetails: (d) => move(d.data, state.key),
        builder: (_, incoming, _) => Container(
          padding: const EdgeInsets.all(8),
          constraints: BoxConstraints(minHeight: wide ? 260 : 110),
          decoration: BoxDecoration(
            borderRadius: smallRadius,
            color: incoming.isEmpty ? context.colors.mist : gold,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: switch (state.key) {
                      'done' => context.colors.green,
                      'doing' => gold,
                      _ => context.colors.muted,
                    },
                  ),
                  const SizedBox(width: 8),
                  Text(context.tr(state.value), style: geist(17, weight: 650)),
                  const Spacer(),
                  label('${cards.length}'),
                ],
              ),
              if (cards.isEmpty)
                Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(context.tr("No cards")),
                ),
              for (final t in cards)
                Padding(
                  key: ValueKey(t['id']),
                  padding: const EdgeInsets.only(top: 12),
                  child: card(t, wide),
                ),
            ],
          ),
        ),
      );

  Widget card(_Row t, bool wide) {
    final p = t['priority'] ?? 'normal';
    final items = (t['checklist'] as List? ?? const []).cast<_Row>();
    final tags = [
      if ((t['category'] ?? '') != '') t['category'],
      ...?(t['labels'] as List?),
    ];
    final comments = (t['events'] as List? ?? [])
        .where((e) => e['kind'] == 'comment')
        .length;
    final content = Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: context.colors.panel,
        border: Border.all(color: context.colors.line),
        borderRadius: smallRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: label("#${t['id']}  ${t['project']}")),
              if (archive && widget.canArchive)
                IconButton(
                  tooltip: context.tr("Recovery"),
                  onPressed: widget.busy
                      ? null
                      : () => patch(t, {'archived': false}),
                  icon: const Icon(Icons.unarchive_outlined),
                )
              else if (!archive && !widget.readOnly)
                PopupMenuButton<String>(
                  enabled: !widget.busy,
                  onSelected: (v) {
                    switch (v) {
                      case 'child':
                        edit(parent: t);
                      case 'archive':
                        patch(t, {'archived': true});
                      case 'talk':
                        edit(task: t, discussion: true);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'talk',
                      child: Text(context.tr("Comments and progress")),
                    ),
                    if (t['parent'] == null)
                      PopupMenuItem(
                        value: 'child',
                        child: Text(context.tr("Sub-task")),
                      ),
                    if (widget.canArchive)
                      PopupMenuItem(
                        enabled: t['archiveLocked'] != true,
                        value: 'archive',
                        child: Text(context.tr("Archiving")),
                      ),
                  ],
                ),
            ],
          ),
          if (t['parent'] != null)
            Text(
              context.tr("Part of #{0}", [t['parent']]),
              style: geist(12, color: context.colors.muted),
            ),
          InkWell(
            onTap: widget.busy
                ? null
                : () => edit(task: t, discussion: archive || widget.readOnly),
            child: Text(t['title'], style: geist(18, weight: 650)),
          ),
          if (t['milestone'] != null)
            Text(
              context.tr("Milestone · {0}", [
                widget.milestones
                        ?.where((p) => p["id"] == t["milestone"])
                        .firstOrNull?["goal"] ??
                    t["milestone"],
              ]),
            ),
          if (t['issue'] != null) _issueSource(context, t['issue']),
          if (widget.openOrder != null &&
              ((!archive && !widget.readOnly) || t['order'] != null))
            OutlinedButton(
              onPressed: widget.busy ? null : () => widget.openOrder!(t),
              child: Text(
                t['order'] == null
                    ? context.tr("Work order")
                    : context.tr("Work order · v{0} · {1}", [
                        t["order"]["version"],
                        t["order"]["sha256"].substring(0, 8),
                      ]),
              ),
            ),
          if (t['order'] != null && t['order']['taskRevision'] != t['revision'])
            Text(
              context.tr("Map since v{0} modified", [t["order"]["version"]]),
            ),
          ..._dependencyInfo(context, t, widget.rows),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in [_priorities[p], ...tags])
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: smallRadius,
                    color: tag != _priorities[p]
                        ? context.colors.mist
                        : switch (p) {
                            'critical' => const Color(0xffffdcd7),
                            'high' => gold,
                            _ => const Color(0xffe0f2eb),
                          },
                  ),
                  child: Text(
                    tag == _priorities[p] ? context.tr(tag) : tag,
                    style: geist(
                      12,
                      weight: 550,
                      color: tag == _priorities[p] ? ink : context.colors.ink,
                    ),
                  ),
                ),
            ],
          ),
          if ((t['agent'] ?? '') != '')
            Text(
              "@${t['agent']}",
              style: geist(13, color: context.colors.muted),
            ),
          if ((t['due'] ?? '') != '')
            Text(
              "${_late(t) ? context.tr("Overdue") : context.tr("Due")} · ${t['due']}",
              style: geist(
                13,
                color: _late(t) ? context.colors.red : context.colors.muted,
              ),
            ),
          if (items.isNotEmpty)
            Material(
              type: MaterialType.transparency,
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                collapsedShape: const Border(),
                dense: true,
                title: Text(
                  context.tr("{0}/{1} done", [
                    items.where((i) => i['done'] == true).length,
                    items.length,
                  ]),
                  style: geist(13, color: context.colors.green),
                ),
                children: [
                  for (final (index, item) in items.indexed)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(item['title']),
                      value: item['done'],
                      onChanged: archive || widget.busy || widget.readOnly
                          ? null
                          : (done) => patch(t, {
                              'checklist': [
                                for (final (i, entry) in items.indexed)
                                  if (i == index)
                                    {...entry, 'done': done == true}
                                  else
                                    entry,
                              ],
                            }),
                    ),
                ],
              ),
            ),
          if (!archive)
            Row(
              children: [
                Expanded(
                  child: _select(
                    t['state'],
                    t['blocked'] == true
                        ? {
                            for (final e in _states.entries)
                              if (e.key == 'todo' || e.key == t['state'])
                                e.key: context.tr(e.value),
                          }
                        : _states.map(
                            (key, value) => MapEntry(key, context.tr(value)),
                          ),
                    widget.busy || widget.readOnly ? null : (v) => move(t, v),
                  ),
                ),
                TextButton.icon(
                  onPressed: widget.busy
                      ? null
                      : () => edit(task: t, discussion: true),
                  icon: const Icon(Icons.chat_bubble_outline, size: 16),
                  label: Text('$comments'),
                ),
              ],
            ),
        ],
      ),
    );
    // Keep repeated status and menu controls attached to the same task
    // when filtering, reordering or moving between lanes.
    final card = Semantics(
      container: true,
      explicitChildNodes: true,
      label: context.tr('Task #{0}', [t['id']]),
      child: content,
    );
    if (archive || !wide || widget.busy || widget.readOnly) return card;
    return Draggable<_Row>(
      data: t,
      feedback: Material(
        color: gold,
        child: Container(
          width: 200,
          padding: const EdgeInsets.all(12),
          child: Text(t['title']),
        ),
      ),
      childWhenDragging: Opacity(opacity: .4, child: card),
      child: card,
    );
  }
}
