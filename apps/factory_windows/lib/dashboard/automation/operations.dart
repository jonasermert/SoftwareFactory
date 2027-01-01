import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart' show download, openGithub;

typedef _Row = Map<String, dynamic>;

class Operations extends StatefulWidget {
  const Operations({
    super.key,
    required this.initial,
    required this.request,
    this.save = download,
  });
  final String initial;
  final Future<String> Function(String, String) request;
  final void Function(String format, String content) save;
  @override
  State<Operations> createState() => _OperationsState();
}

class _OperationsState extends State<Operations> {
  late _Row data = {'project': widget.initial};
  String page = 'queue', error = '';
  final filter = TextEditingController();
  bool busy = false, experiments = false;
  int generation = 0;
  Timer? inboxTimer;

  @override
  void dispose() {
    inboxTimer?.cancel();
    filter.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([_Row extra = const {}]) async {
    if (busy) return;
    inboxTimer?.cancel();
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final project = extra['project'] ?? data['project'];
      final nextPage = extra['page'] ?? page;
      final resume =
          page == 'timeline' &&
          extra['project'] == null &&
          extra['page'] == null &&
          data['cards'] != null;
      final cursor = resume ? data['cursor'] as int : 0;
      final result = jsonDecode(
        await widget.request(
          'overview',
          jsonEncode({
            'action': 'operations',
            'page': page,
            'cursor': cursor,
            'project': data['project'],
            ...extra,
          }),
        ),
      ) as _Row;
      if (!mounted) return;
      if (result['error'] != null) {
        error = result['error'];
        return;
      }
      if (result['project'] is! String ||
          (project != '' && result['project'] != project) ||
          result['cards'] is! List ||
          (nextPage == 'timeline' &&
              (result['cursor'] is! int || result['cursor'] < cursor))) {
        throw const FormatException();
      }
      if (resume) {
        final events = <String, _Row>{};
        for (final e in [...data['cards'], ...result['cards']]) {
          final k = e['eventKey'];
          if (k != null &&
              (events[k]?['finished'] != true || e['finished'] == true))
            events[k] = e;
        }
        result['cards'] = [
          for (final e in result['cards'])
            if (e['eventKey'] == null) e,
          ...(events.values.toList()
            ..sort((a, b) => b['at'].compareTo(a['at']))),
        ];
      }
      data = result;
      page = nextPage;
      generation++;
      if (page == 'p90') {
        inboxTimer = Timer(const Duration(seconds: 15), () {
          if (mounted && page == 'p90') load();
        });
      }
      if (extra.isNotEmpty) filter.clear();
    } catch (_) {
      error = 'Please reload.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          if (error.isNotEmpty) {
            // Discard all actions and the incremental cursor together. A
            // retry must reload the selected project from the beginning.
            data = {'project': data['project']};
            filter.clear();
          }
        });
      }
    }
  }

  Future<void> findArea(_Row options) async {
    final project = data['project'];
    var query = '';
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, refresh) {
          final matches = options.entries
              .where((e) => '${e.key} ${e.value}'.toLowerCase().contains(query))
              .toList();
          return Dialog(
            child: SizedBox(
              width: 460,
              height: 500,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: context.tr('Find area'),
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (v) =>
                          refresh(() => query = v.trim().toLowerCase()),
                      onSubmitted: (_) {
                        if (matches.length == 1)
                          Navigator.pop(dialog, matches.single.key);
                      },
                    ),
                  ),
                  Expanded(
                    child: matches.isEmpty
                        ? Center(child: Text(context.tr('No hits')))
                        : ListView.builder(
                            itemCount: matches.length,
                            itemBuilder: (_, i) {
                              final entry = matches[i];
                              return ListTile(
                                selected: entry.key == page,
                                title: Text(entry.value),
                                onTap: () => Navigator.pop(dialog, entry.key),
                              );
                            },
                          ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: Text(context.tr('Cancel')),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    // The inbox may have refreshed while the picker was open.
    if (!mounted ||
        result == null ||
        page == result ||
        data['project'] != project ||
        data['sections']?[result] != options[result])
      return;
    await load({'page': result});
  }

  List get _experiments => data['experiments'] as List? ?? const [];

  /// The areas for daily work, all areas when experiments are switched on, and
  /// always the open one. The search still covers every area.
  _Row _areas() => {
    for (final e in (data['sections'] as _Row).entries)
      if (experiments || e.key == page || !_experiments.contains(e.key))
        e.key: e.value,
  };

  Widget choice(String label, String field, String value, _Row options) =>
      DropdownButtonFormField<String>(
        key: ValueKey('$field-$value-${options.length}'),
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: field == 'page' && (data['sections'] as Map).length > 6
              ? IconButton(
                  tooltip: context.tr('Find area'),
                  icon: const Icon(Icons.search),
                  onPressed: busy ? null : () => findArea(data['sections']),
                )
              : null,
        ),
        initialValue: value,
        isExpanded: true,
        items: [
          for (final e in options.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: busy
            ? null
            : (v) {
                if (v != null)
                  load({field: v, if (field == 'project') 'page': 'queue'});
              },
      );
  @override
  Widget build(BuildContext context) {
    final query = filter.text.toLowerCase();
    final visible = (data['cards'] as List? ?? [])
        .where(
          (r) => '${r["title"]} ${r["lines"]}'.toLowerCase().contains(query),
        )
        .toList();
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
      title: Text(context.tr("Operations")),
      content: SizedBox(
        width: 660,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (data['projects'] != null)
                choice(context.tr("Test project"), 'project', data['project'], {
                  for (final p in data['projects']) p as String: p,
                }),
              if (data['sections'] != null)
                choice(context.tr("Area"), 'page', page, _areas()),
              if (_experiments.isNotEmpty)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr("Show experiments and evidence")),
                  subtitle: Text(
                    context.tr(
                      "Areas about how Software Factory was built. They are not needed for daily work.",
                    ),
                  ),
                  value: experiments,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => experiments = v),
                ),
              TextField(
                controller: filter,
                decoration: InputDecoration(
                  labelText: context.tr("Filtering entries"),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (busy) const LinearProgressIndicator(),
              if (error.isNotEmpty)
                liveMessage(
                  context.tr(error),
                  urgent: true,
                  style: TextStyle(color: context.colors.red),
                ),
              if ((data['notice'] ?? '').isNotEmpty) Text(data['notice']),
              if (!busy && visible.isEmpty)
                Text(context.tr("No suitable entries.")),
              for (final r in visible) ...[
                const Divider(height: 28),
                Semantics(
                  container: true,
                  header: true,
                  headingLevel: 3,
                  child: Text(
                    r['title'],
                    style: geist(17, color: gold, weight: 650),
                  ),
                ),
                for (final line in r['lines']) copyableText(line),
                if (r['images'] != null)
                  SizedBox(
                    height: 260,
                    child: InteractiveViewer(
                      maxScale: 12,
                      constrained: false,
                      child: Row(
                        children: [
                          for (final frame in (r['images'] as List).indexed)
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: Column(
                                children: [
                                  Text(
                                    r['images'].length == 1
                                        ? context.tr("Current")
                                        : [
                                            context.tr("Reference"),
                                            context.tr("Current"),
                                            context.tr("Difference"),
                                          ][frame.$1],
                                  ),
                                  Image.memory(
                                    base64Decode(frame.$2 as String),
                                    filterQuality: FilterQuality.none,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if ((r['url'] ?? '').startsWith('https://github.com/'))
                  TextButton(
                    onPressed: () => openGithub(r['url']),
                    child: Text(context.tr("Opening the source ↗")),
                  ),
                if (r['export'] != null)
                  OutlinedButton(
                    onPressed: () => widget.save(
                      r['format'] == 'md' ? 'report-md' : 'report',
                      r['export'],
                    ),
                    child: Text(context.tr("Export report")),
                  ),
                for (final a in r['actions'])
                  _Controls(
                    // Multiple steps offer the same report for one run.
                    key: ValueKey((generation, a)),
                    action: a,
                    send: busy || error.isNotEmpty ? null : load,
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => load(),
          child: Text(context.tr("Update status")),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr("Close")),
        ),
      ],
    );
  }
}

class _Controls extends StatefulWidget {
  const _Controls({super.key, required this.action, this.send});
  final _Row action;
  final ValueChanged<_Row>? send;
  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  final values = <String, String>{};
  @override
  Widget build(BuildContext context) {
    final a = widget.action, fields = a['fields'] as _Row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in fields.entries)
          if (e.value is List)
            DropdownButtonFormField<String>(
              decoration: InputDecoration(labelText: e.key),
              isExpanded: true,
              items: [
                for (final k in e.value)
                  DropdownMenuItem(value: k as String, child: Text(k)),
              ],
              onChanged: (v) => setState(() => values[e.key] = v ?? ''),
            )
          else
            TextField(
              decoration: InputDecoration(labelText: e.key, hintText: e.value),
              maxLines: e.key.contains('JSON') ? 5 : 1,
              onChanged: (v) => setState(() => values[e.key] = v),
            ),
        OutlinedButton(
          onPressed:
              widget.send == null ||
                  fields.keys.any((k) => (values[k] ?? '').trim().isEmpty)
              ? null
              : () => widget.send!({
                  'op': a['op'],
                  'ref': a['ref'],
                  'fields': {...?a['fixed'] as Map?, ...values},
                }),
          child: Text(a['label']),
        ),
      ],
    );
  }
}
