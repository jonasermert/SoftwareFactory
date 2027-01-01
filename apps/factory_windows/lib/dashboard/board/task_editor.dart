part of 'tasks.dart';

// Flutter's maxLength counts grapheme clusters. The task API counts
// Unicode code points, so a cluster can still push a draft over its limit.
InputDecoration _boardInput(
  BuildContext context,
  String label,
  String value,
  int limit, {
  Widget? suffixIcon,
}) {
  final count = value.runes.length;
  return InputDecoration(
    labelText: label,
    counterText: '$count/$limit',
    errorText: count > limit
        ? context.tr('Maximum {0} characters', [limit])
        : null,
    suffixIcon: suffixIcon,
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.panel,
    required this.task,
    required this.parent,
    required this.discussion,
  });
  final TaskPanel panel;
  final _Row? task, parent;
  final bool discussion;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final t = widget.task;
  late String project =
      t?['project'] ??
      widget.parent?['project'] ??
      widget.panel.project ??
      widget.panel.projects.first['key'];
  late String title = t?['title'] ?? '',
      agent = t?['agent'] ?? '',
      priority = t?['priority'] ?? 'normal',
      due = t?['due'] ?? '',
      description = t?['description'] ?? '',
      category = t?['category'] ?? '',
      tags = (t?['labels'] ?? []).join(', ');
  late final items = [
    for (final entry in t?['checklist'] ?? []) _Row.from(entry),
  ];
  late final initialIds = List<int>.from(t?['dependsOn'] ?? []);
  late final ids = [...initialIds];
  Widget prerequisites() {
    final rows = {
      for (final row in widget.panel.rows)
        if (row['project'] == project) row['id'] as int: row,
    };
    final excluded = <int>{};
    final queue = <int>[if (t != null) t!['id'] as int];
    while (queue.isNotEmpty) {
      final key = queue.removeLast();
      if (excluded.add(key))
        queue.addAll((rows[key]?['successors'] as List? ?? []).cast<int>());
    }
    final choices = <String, String>{
      for (final entry in rows.entries)
        if (!excluded.contains(entry.key) &&
            !ids.contains(entry.key) &&
            entry.value['archived'] != true)
          entry.key.toString(): '#${entry.key} ${entry.value["title"]}',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label(context.tr("Conditions")),
        _select(
          '',
          {
            '': choices.isEmpty
                ? context.tr('No other card available')
                : context.tr('Add prerequisite'),
            ...choices,
          },
          choices.isEmpty
              ? null
              : (v) {
                  if (v.isNotEmpty) setState(() => ids.add(int.parse(v)));
                },
        ),
        for (final id in ids)
          Row(
            children: [
              Expanded(
                child: Text(
                  '#$id ${rows[id]?["title"]} · ${rows[id]?["blocked"] == true ? context.tr("Blocked") : context.tr(_states[rows[id]?["state"]] ?? 'Unknown')}',
                ),
              ),
              IconButton(
                tooltip: context.tr("Remove prerequisite #{0}", [id]),
                onPressed: () => setState(() => ids.remove(id)),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
      ],
    );
  }

  String comment = '';
  final item = TextEditingController();
  static const _itemLimit = 140;

  bool _validChecklistTitle(String value) =>
      value.trim().isNotEmpty && value.trim().runes.length <= _itemLimit;

  void _addChecklistItem() {
    final title = item.text.trim();
    if (items.length >= 40 || !_validChecklistTitle(title)) return;
    setState(() {
      items.add({'title': title, 'done': false});
      item.clear();
    });
  }

  Future<void> _renameChecklistItem(_Row entry) async {
    var title = entry['title'] as String;
    final next = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final label = context.tr('Checklist item');
          void confirm() {
            if (_validChecklistTitle(title)) {
              Navigator.pop(context, title.trim());
            }
          }

          return AlertDialog(
            title: Text(context.tr('Edit checklist item')),
            content: TextFormField(
              autofocus: true,
              initialValue: title,
              maxLength: _itemLimit,
              decoration: _boardInput(context, label, title.trim(), _itemLimit),
              onChanged: (value) => update(() => title = value),
              onFieldSubmitted: (_) => confirm(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.tr('Cancel')),
              ),
              FilledButton(
                onPressed: _validChecklistTitle(title) ? confirm : null,
                child: Text(context.tr('Apply')),
              ),
            ],
          );
        },
      ),
    );
    if (mounted && next != null) {
      setState(() => entry['title'] = next);
    }
  }

  @override
  void dispose() {
    item.dispose();
    super.dispose();
  }

  List<String> get labels => tags
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .toList();
  void submit() {
    if (widget.discussion) {
      Navigator.pop(context, {..._ref(t!), 'comment': comment});
      return;
    }
    final data = {
      'title': title,
      'priority': priority,
      'category': category,
      'description': description,
      'agent': agent,
      'due': due,
      'labels': labels,
      'checklist': items,
      if (jsonEncode(ids) != jsonEncode(initialIds)) 'dependsOn': ids,
    };
    if (t == null) {
      Navigator.pop(context, {
        ...data,
        'project': project,
        if (widget.parent != null) 'parent': widget.parent!['id'],
      });
    } else {
      data.removeWhere((k, v) => jsonEncode(v) == jsonEncode(t![k]));
      Navigator.pop(
        context,
        data.isEmpty ? null : {..._ref(t!), 'patch': data},
      );
    }
  }

  Future<void> calendar() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(due) ?? DateTime.now(),
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (mounted && date != null)
      setState(() => due = date.toIso8601String().substring(0, 10));
  }

  Widget field(
    String name,
    String value,
    int limit,
    ValueChanged<String> change, {
    int lines = 1,
    bool splitLabels = false,
    Key? key,
  }) => TextFormField(
    key: key,
    initialValue: value,
    maxLines: lines,
    maxLength: limit,
    decoration: splitLabels
        ? InputDecoration(labelText: name)
        : _boardInput(context, name, value, limit),
    onChanged: (v) => setState(() => change(v)),
  );
  @override
  Widget build(BuildContext context) {
    final archived = t?['archived'] == true || widget.panel.readOnly;
    final invalid =
        labels.length > 12 || labels.any((s) => s.runes.length > 32);
    final ready = widget.discussion
        ? comment.trim().isNotEmpty && comment.runes.length <= 2000
        : title.trim().isNotEmpty &&
              title.runes.length <= 140 &&
              category.runes.length <= 50 &&
              description.runes.length <= 6000 &&
              !invalid &&
              item.text.trim().isEmpty;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 24),
      title: Text(
        widget.discussion
            ? context.tr("Comments and progress")
            : t != null
            ? context.tr("Task #{0}", [t!['id']])
            : widget.parent == null
            ? context.tr("Create task")
            : context.tr("Sub-task to #{0}", [widget.parent!['id']]),
      ),
      content: SizedBox(
        width: 490,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: widget.discussion
                ? [
                    if (t?['issue'] != null) _issueSource(context, t!['issue']),
                    Text(title, style: geist(18, weight: 650)),
                    if (t != null)
                      ..._dependencyInfo(context, t!, widget.panel.rows),
                    if (archived) _preview(context, description),
                    if (!archived)
                      field(
                        context.tr("Comments"),
                        comment,
                        2000,
                        (v) => comment = v,
                        lines: 3,
                      ),
                    for (final event in t?['events'] ?? []) ...[
                      const Divider(),
                      Text(
                        "${event['created']} · ${event['kind']}",
                        style: geist(12, color: context.colors.muted),
                      ),
                      Text(event['message']),
                    ],
                  ]
                : [
                    if (t?['issue'] != null) _issueSource(context, t!['issue']),
                    if (t == null && widget.parent == null)
                      _select(
                        project,
                        {
                          for (final p in widget.panel.projects)
                            p['key']: p['key'],
                        },
                        (v) => setState(() {
                          if (project != v) ids.clear();
                          project = v;
                        }),
                      ),
                    field(
                      context.tr("Title"),
                      title,
                      140,
                      (v) => title = v,
                      key: const ValueKey('task-title'),
                    ),
                    prerequisites(),
                    label(context.tr("Priority")),
                    _select(
                      priority,
                      _priorities.map(
                        (key, value) => MapEntry(key, context.tr(value)),
                      ),
                      (v) => setState(() => priority = v),
                    ),
                    label(context.tr("Worker · Only allocation")),
                    _select(agent, {
                      '': context.tr('Not allocated'),
                      if (agent != '') agent: agent,
                      for (final a in widget.panel.agents) a['name']: a['name'],
                    }, (v) => setState(() => agent = v)),
                    Wrap(
                      children: [
                        TextButton.icon(
                          onPressed: calendar,
                          icon: const Icon(Icons.calendar_today),
                          label: Text(
                            due.isEmpty
                                ? context.tr("Select the maturity date")
                                : due,
                          ),
                        ),
                        if (due != '')
                          IconButton(
                            tooltip: context.tr("Remove date"),
                            onPressed: () => setState(() => due = ''),
                            icon: const Icon(Icons.clear),
                          ),
                      ],
                    ),
                    field(
                      context.tr("Category"),
                      category,
                      50,
                      (v) => category = v,
                    ),
                    field(
                      context.tr("Separate labels with comma"),
                      tags,
                      420,
                      (v) => tags = v,
                      splitLabels: true,
                    ),
                    if (invalid)
                      Text(
                        context.tr("Maximal 12 Labels with each 32 Characters"),
                        style: geist(13, color: context.colors.red),
                      ),
                    field(
                      context.tr("Description · Markdown"),
                      description,
                      6000,
                      (v) => description = v,
                      lines: 4,
                    ),
                    if (description.isNotEmpty) _preview(context, description),
                    label(context.tr("Checklist")),
                    for (final entry in items)
                      // CheckboxListTile merges its secondary action into
                      // the checkbox. Keep removal independently reachable.
                      Row(
                        children: [
                          const SizedBox(width: 16),
                          IconButton(
                            tooltip: context.tr("Remove {0}", [entry["title"]]),
                            onPressed: () =>
                                setState(() => items.remove(entry)),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Expanded(
                            child: CheckboxListTile(
                              value: entry['done'],
                              title: Text(entry['title']),
                              onChanged: (v) =>
                                  setState(() => entry['done'] = v),
                            ),
                          ),
                          IconButton(
                            tooltip: context.tr('Edit {0}', [entry['title']]),
                            onPressed: () => _renameChecklistItem(entry),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ],
                      ),
                    if (items.length < 40)
                      TextField(
                        controller: item,
                        maxLength: _itemLimit,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _addChecklistItem(),
                        decoration: _boardInput(
                          context,
                          context.tr("Checklist item"),
                          item.text.trim(),
                          _itemLimit,
                          suffixIcon: IconButton(
                            tooltip: context.tr("Add"),
                            onPressed: _validChecklistTitle(item.text)
                                ? _addChecklistItem
                                : null,
                            icon: const Icon(Icons.add),
                          ),
                        ),
                      ),
                  ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(archived ? context.tr("Close") : context.tr("Cancel")),
        ),
        if (!archived)
          FilledButton(
            onPressed: ready ? submit : null,
            child: Text(
              widget.discussion ? context.tr("Commentary") : context.tr("Save"),
            ),
          ),
      ],
    );
  }
}

// Render a small Markdown subset as plain Flutter spans, without HTML or remote resources.
Widget _preview(BuildContext context, String source) => Container(
  width: double.infinity,
  color: context.colors.mist,
  padding: const EdgeInsets.all(10),
  margin: const EdgeInsets.only(bottom: 16),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final line in source.split('\n'))
        Text.rich(
          TextSpan(
            style: line.startsWith('# ') ? geist(18, weight: 650) : geist(14),
            children: _inline(
              line
                  .replaceFirst(RegExp(r'^# '), '')
                  .replaceFirst(RegExp(r'^- '), '• '),
            ),
          ),
        ),
    ],
  ),
);
List<TextSpan> _inline(String line) {
  final spans = <TextSpan>[];
  int end = 0;
  for (final m in RegExp(r'\*\*([^*]+)\*\*|`([^`]+)`').allMatches(line)) {
    spans.add(TextSpan(text: line.substring(end, m.start)));
    spans.add(
      TextSpan(
        text: m[1] ?? m[2],
        style: m[1] != null ? geist(14, weight: 700) : geist(14, mono: true),
      ),
    );
    end = m.end;
  }
  return [...spans, TextSpan(text: line.substring(end))];
}
