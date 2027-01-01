part of 'tasks.dart';

extension _BoardViews on _TaskPanelState {
  // Match the saved-view API without constraining temporary local searches.
  static final _nonPrintable = RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true);

  String? _saveError(String name, String search) {
    if (name.isEmpty) return 'Please enter a name.';
    if (name.runes.length > 60 || _nonPrintable.hasMatch(name)) {
      return 'Use up to 60 printable characters for the view name.';
    }
    if (search.runes.length > 200 || _nonPrintable.hasMatch(search)) {
      return 'Use up to 200 printable characters for a saved search.';
    }
    return null;
  }

  _Row? get activeView =>
      taskWidget.views?.where((v) => v['id'] == selectedView).firstOrNull;

  // Changing the startup flag also advances the revision. Compare the
  // actual saved fields so that a startup toggle preserves local edits.
  bool get viewChanged {
    final current = activeView;
    final filters = current?['filters'];
    return current != null &&
        current['reason'] == null &&
        filters is _Row &&
        (openedName != current['name'] || !mapEquals(openedFilters, filters));
  }

  String? get viewReason {
    if (selectedView == null) return null;
    if (activeView == null) return 'View has been deleted. Please reset.';
    return switch (activeView?['reason']) {
      'closed' => 'Milestone completed. Please select or reset another view.',
      'missing' => 'Milestone no longer available. Please reset.',
      'project' => 'Project removed or access revoked. Please reset.',
      null when viewChanged =>
        'Saved view changed. Retry to load its filters or reset.',
      null when activeView?['filters'] is _Row => null,
      _ => 'View not available. Check name, release and current status.',
    };
  }

  int compareTasks(_Row a, _Row b) {
    const rank = ['critical', 'high', 'normal', 'low'];
    String due(_Row row) =>
        (row['due'] ?? '') == '' ? '9999-99-99' : row['due'];
    final order = switch (sort) {
      'priority' =>
        rank
            .indexOf(a['priority'] ?? 'normal')
            .compareTo(rank.indexOf(b['priority'] ?? 'normal')),
      'due' => due(a).compareTo(due(b)),
      'oldest' => (a['id'] as int).compareTo(b['id']),
      _ => 0,
    };
    return order != 0 ? order : (b['id'] as int).compareTo(a['id']);
  }

  void applyView([_Row? row]) {
    if (row != null &&
        !const ['closed', 'missing', 'project'].contains(row['reason']) &&
        (row['reason'] != null || row['filters'] is! _Row)) {
      throw const FormatException();
    }
    final f = row?['filters'] as _Row? ?? {};
    final key = f['project'] ?? '';
    taskWidget.setProject?.call(key == '' ? null : key);
    updateView(() {
      selectedView = row?['id'];
      openedName = row?['name'];
      openedFilters = row == null || row['reason'] != null ? null : Map.of(f);
      nameInput.text = row?['name'] ?? '';
      searchInput.text = f['search'] ?? '';
      query = searchInput.text.trim().toLowerCase();
      archive = f['archive'] ?? false;
      onlyBlocked = f['blocked'] ?? false;
      overdue = f['overdue'] ?? false;
      priority = f['priority'] ?? '';
      agent = f['agent'] ?? '';
      planFilter = f['milestone'] ?? '';
      sort = f['sort'] ?? 'newest';
      openingView = null;
      feedback = '';
    });
  }

  Future<void> changeView(String action, [_Row? row]) async {
    if (pendingView || taskWidget.refreshViews == null) return;
    final name = nameInput.text.trim();
    if (action == 'saveView') {
      final error = _saveError(name, searchInput.text);
      if (error != null) {
        updateView(() => feedback = error);
        return;
      }
    }
    if (action == 'deleteView') {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.tr("Delete personal view?")),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr("Cancel")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.tr("Delete")),
            ),
          ],
        ),
      );
      if (!mounted || yes != true) return;
    }
    updateView(() {
      if (action == 'openView') openingView = row!['id'];
      pendingView = true;
      feedback = '';
    });
    try {
      final next = await taskWidget.refreshViews!({
        'action': action,
        'view': row?['id'],
        if (action != 'openView') 'revision': row?['revision'],
        if (action == 'saveView') ...{
          'name': name,
          'filters': {
            'project': taskWidget.project ?? '',
            'priority': priority,
            'agent': agent,
            'search': searchInput.text,
            'overdue': overdue,
            'blocked': onlyBlocked,
            'archive': archive,
            'milestone': planFilter,
            'sort': sort,
          },
        },
      });
      if (!mounted) return;
      if (next == null) throw const FormatException();
      if (action == 'deleteView') {
        applyView();
      } else if (action == 'defaultView') {
        updateView(
          () => feedback = row == null
              ? 'Start view removed.'
              : 'Start view set.',
        );
      } else {
        applyView(
          next.firstWhere(
            (v) => action == 'saveView'
                ? v['name'] == name
                : v['id'] == row?['id'],
          ),
        );
      }
    } catch (_) {
      if (mounted)
        updateView(
          () => feedback =
              'View not available. Check name, release and current status.',
        );
    } finally {
      if (mounted) updateView(() => pendingView = false);
    }
  }

  Widget viewControls() {
    final current = activeView;
    final disabled = pendingView || taskWidget.busy;
    final agents = <String, String>{
      '': context.tr('All Workers'),
      if (agent != '') agent: agent,
      for (final a in taskWidget.agents) a['name']: a['name'],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: [
            SizedBox(
              width: 220,
              child: _select(
                current?['id'].toString() ?? '',
                {
                  '': context.tr('Standard view'),
                  for (final v in taskWidget.views!)
                    v['id'].toString():
                        '${v["startup"] == true ? "★ " : ""}${v["name"]}',
                },
                disabled
                    ? null
                    : (v) {
                        if (v == '') {
                          applyView();
                        } else {
                          changeView(
                            'openView',
                            taskWidget.views!.firstWhere(
                              (r) => r['id'].toString() == v,
                            ),
                          );
                        }
                      },
              ),
            ),
            SizedBox(
              width: 180,
              child: _select(sort, {
                'newest': context.tr('Latest first'),
                'oldest': context.tr('Oldest first'),
                'due': context.tr('Duration date'),
                'priority': context.tr('Priority first'),
              }, (v) => updateView(() => sort = v)),
            ),
            SizedBox(
              width: 180,
              child: _select(agent, agents, (v) => updateView(() => agent = v)),
            ),
            TextButton(
              onPressed: disabled ? null : () => applyView(),
              child: Text(context.tr("Reset")),
            ),
          ],
        ),
        Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
            title: Text(context.tr("Managing views")),
            tilePadding: EdgeInsets.zero,
            children: [
              TextField(
                controller: nameInput,
                maxLength: 60,
                decoration: InputDecoration(labelText: context.tr("View name")),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: disabled || viewReason != null
                        ? null
                        : () => changeView('saveView'),
                    child: Text(context.tr("Newly save")),
                  ),
                  if (current != null) ...[
                    TextButton(
                      onPressed: disabled || viewReason != null
                          ? null
                          : () => changeView('saveView', current),
                      child: Text(context.tr("Save changes")),
                    ),
                    TextButton(
                      onPressed: disabled || viewChanged
                          ? null
                          : () => changeView(
                              'defaultView',
                              current['startup'] == true ? null : current,
                            ),
                      child: Text(
                        current['startup'] == true
                            ? context.tr("Remove start view")
                            : context.tr("As a start view"),
                      ),
                    ),
                    TextButton(
                      onPressed: disabled || viewChanged
                          ? null
                          : () => changeView('deleteView', current),
                      child: Text(context.tr("Delete view")),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (feedback.isNotEmpty) liveMessage(context.tr(feedback)),
      ],
    );
  }
}
