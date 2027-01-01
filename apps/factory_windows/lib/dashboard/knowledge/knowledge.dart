import 'dart:async';
import 'dart:convert';

import 'package:factory_core/knowledge_export.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';

import 'package:factory_dashboard/knowledge/handbook.dart';

import '../projects/project_picker.dart';

import 'package:factory_dashboard/platform/release_links.dart';

import '../platform/native_hooks.dart';

typedef _Map = Map<String, dynamic>;

bool _canOpenSource(_Map meta, _Map hit) {
  final url = hit['url'];
  return url is String &&
      allowedGithubLink(url) &&
      url ==
          'https://github.com/${meta["repository"]}/blob/${meta["head"]}/${hit["path"]}#L${hit["start"]}-L${hit["end"]}';
}

class KnowledgePanel extends StatefulWidget {
  const KnowledgePanel({
    super.key,
    required this.projects,
    required this.initial,
    required this.request,
    this.save = download,
    this.open = openGithub,
    this.admin = false,
  });
  final List<_Map> projects;
  final String? initial;
  final Future<String> Function(String, String) request;
  final void Function(String, String) save;
  final void Function(String) open;
  final bool admin;
  @override
  State<KnowledgePanel> createState() => _KnowledgeState();
}

class _KnowledgeState extends State<KnowledgePanel> {
  final input = TextEditingController();
  String? get initialProject =>
      widget.projects.any((p) => p['key'] == widget.initial)
      ? widget.initial
      : widget.projects.firstOrNull?['key'];
  late String? project = initialProject;
  String mode = 'hybrid', submitted = '';
  int epoch = 0;
  bool loading = false;
  _Map? result;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    search();
  }

  @override
  void didUpdateWidget(KnowledgePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial ||
        !widget.projects.any((p) => p['key'] == project)) {
      final next = initialProject;
      if (project == next) return;
      project = next;
      input.clear();
      if (next == null) {
        epoch++;
        _poll?.cancel();
        result = null;
        loading = false;
      } else {
        search();
      }
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> search() => _load();

  /// Switches the source search on or off, or builds its index again.
  Future<void> change(String action) => _load(action: action);

  /// A quiet refresh keeps the current message while the index is built.
  Future<void> _load({String? action, bool quiet = false}) async {
    final key = project;
    if (key == null) return;
    _poll?.cancel();
    final id = ++epoch;
    final query = quiet ? submitted : input.text.trim();
    setState(() {
      loading = true;
      submitted = query;
      if (!quiet) result = null;
    });
    try {
      final json = await widget.request(
        'knowledge',
        jsonEncode({
          'project': key,
          if (action != null)
            'action': action
          else ...{
            'query': query,
            'mode': mode,
          },
        }),
      );
      if (!mounted || id != epoch) return;
      result = decodeKnowledgeResponse(json, key);
      if (result!['building'] == true)
        _poll = Timer(const Duration(seconds: 2), () => _load(quiet: true));
    } catch (_) {
      if (mounted && id == epoch) result = {'status': 'unavailable'};
    } finally {
      if (mounted && id == epoch) setState(() => loading = false);
    }
  }

  void export() {
    widget.save(
      'knowledge',
      const JsonEncoder.withIndent('  ').convert(sourceBundle(result!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = result?['status'];
    final hits = status == 'ready'
        ? (result!['hits'] as List).cast<_Map>()
        : const <_Map>[];
    final meta = result?['meta'] as _Map?;
    final head = meta?['head'];
    final building = result?['building'] == true;
    final managed = result?['managed'] == true;
    final off = status == 'disabled';
    final reason = switch (status) {
      _ when building => context.tr(
        "The project sources are being read. This page updates by itself.",
      ),
      _ when result?['issue'] == 'checkout' => context.tr(
        "This project has no connected folder. Connect it under Projects → Checkouts first.",
      ),
      _ when result?['issue'] == 'installed' => context.tr(
        "This installation does not contain the sources of Software Factory. Choose one of your connected projects.",
      ),
      _ when result?['issue'] == 'limit' => context.tr(
        "This project is too large for the source search. An index holds up to 1,000 files and 4 MB for code and the same for documents.",
      ),
      _ when result?['issue'] != null => context.tr(
        "The sources could not be read. Check the connected folder and its GitHub address.",
      ),
      'disabled' when widget.admin => context.tr(
        "Source search is off for this project. Once it is on, everyone with access to the project can read excerpts of its code and documents here. The index stays on this computer.",
      ),
      'disabled' => context.tr(
        "Source search is off for this project. An administrator can switch it on. The guides work without it.",
      ),
      'missing' => context.tr(
        "No index is available. Run factory knowledge index {0} on the server.",
        [project],
      ),
      'stale' => context.tr(
        "New commit detected. Run factory knowledge index {0} to restore source access.",
        [project],
      ),
      'unavailable' => context.tr(
        "Index or checkout not available. Check project linking and git access.",
      ),
      _ => null,
    };
    final language = Localizations.localeOf(context).languageCode;
    final found = findGuides(input.text, language);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 430,
              child: TextField(
                controller: input,
                maxLength: 240,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => search(),
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: context.tr(
                    project != null && reason == null
                        ? "Search guides and project sources"
                        : "Search guides",
                  ),
                  counterText: '',
                ),
              ),
            ),
            if (project != null && reason == null)
              for (final entry in {
                'hybrid': 'Hybrid',
                'literal': 'Word search',
              }.entries)
                ChoiceChip(
                  label: Text(context.tr(entry.value)),
                  selected: mode == entry.key,
                  onSelected: (_) {
                    mode = entry.key;
                    search();
                  },
                ),
            FilledButton(
              onPressed: loading ? null : search,
              child: Text(context.tr("Search")),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _heading(context.tr("Guides")),
        const SizedBox(height: 10),
        if (found.isEmpty)
          liveMessage(
            context.tr("No matching guides."),
            style: geist(15, color: context.colors.muted),
          )
        else
          _GuideList(guides: found, language: language, open: widget.open),
        const SizedBox(height: 28),
        _heading(context.tr("Project sources")),
        const SizedBox(height: 10),
        if (project == null) Text(context.tr("No released projects.")),
        ProjectPicker(
          projects: widget.projects,
          selected: project,
          onChanged: (value) {
            if (project == value) return;
            project = value;
            input.clear();
            search();
          },
        ),
        const SizedBox(height: 18),
        if (loading) const LinearProgressIndicator(),
        if (meta != null)
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                meta['repository'] is String
                    ? meta['repository']
                    : meta['project'],
                style: geist(17, weight: 650),
              ),
              if (meta['files'] is int && meta['chunks'] is int)
                Text(
                  context.tr("{0} Files · {1} Sections", [
                    meta['files'],
                    meta['chunks'],
                  ]),
                  style: geist(14, color: context.colors.muted),
                ),
              if (head is String && head.isNotEmpty)
                Tooltip(
                  message: head,
                  child: Text(
                    head.length > 12 ? head.substring(0, 12) : head,
                    style: geist(13, mono: true),
                  ),
                ),
              if (status == 'ready')
                Text(
                  context.tr("●  Current"),
                  style: geist(13, color: context.colors.green, weight: 600),
                ),
              IconButton(
                tooltip: context.tr("Checking the index"),
                onPressed: search,
                icon: const Icon(Icons.refresh, size: 19),
              ),
            ],
          ),
        if (reason != null) ...[
          const SizedBox(height: 12),
          Semantics(
            container: true,
            liveRegion: true,
            child: SelectableText(
              reason,
              style: geist(
                15,
                color: status == 'stale' && !building
                    ? context.colors.red
                    : context.colors.muted,
              ),
            ),
          ),
          if (!building) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (widget.admin && off && result?['issue'] == null)
                  FilledButton(
                    onPressed: loading ? null : () => change('enable'),
                    child: Text(context.tr("Switch on source search")),
                  )
                else if (widget.admin && !off && result?['issue'] != null)
                  FilledButton(
                    onPressed: loading ? null : () => change('build'),
                    child: Text(context.tr("Read sources again")),
                  ),
                if (meta == null)
                  OutlinedButton(
                    onPressed: search,
                    child: Text(context.tr("Check again")),
                  ),
              ],
            ),
          ],
        ],
        // An unreadable answer does not say who controls the search.
        if (widget.admin && !managed && result?['hits'] != null && !off)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextButton(
              onPressed: loading && !building ? null : () => change('disable'),
              child: Text(context.tr("Switch off source search")),
            ),
          ),
        if (project != null && reason == null) ...[
          const SizedBox(height: 16),
          if (!loading && submitted.isEmpty && hits.isEmpty)
            Text(
              context.tr(
                "Search for a term like “test coverage”. Hybrid also considers related words from the project.",
              ),
              style: geist(15, color: context.colors.muted),
            ),
          if (!loading && submitted.isNotEmpty && hits.isEmpty)
            liveMessage(context.tr("No suitable sources.")),
          if (status == 'ready') ...[
            Wrap(
              spacing: 18,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (submitted.isNotEmpty && hits.isNotEmpty)
                  Text(
                    context.tr("{0} Sources of „{1}“", [
                      hits.length,
                      submitted,
                    ]),
                    style: geist(19, weight: 650),
                  ),
                OutlinedButton.icon(
                  onPressed: export,
                  icon: const Icon(Icons.download, size: 18),
                  label: Text(context.tr("Context as JSON")),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (hits.isNotEmpty)
              Text(
                context.tr(
                  "Automatically found sections. Check before transfer.",
                ),
                style: geist(13, color: context.colors.muted),
              ),
            const SizedBox(height: 14),
            for (final hit in hits)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.colors.panel,
                  borderRadius: smallRadius,
                  border: Border.all(color: context.colors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            hit['path'],
                            style: geist(15, weight: 650, mono: true),
                          ),
                        ),
                        if (meta != null && _canOpenSource(meta, hit))
                          IconButton(
                            tooltip: context.tr("Open Source on GitHub"),
                            onPressed: () => openGithub(hit['url']),
                            icon: const Icon(Icons.open_in_new, size: 19),
                          ),
                      ],
                    ),
                    Text(
                      hit['score'] is! num
                          ? context.tr("Lines {0}–{1}", [
                              hit['start'],
                              hit['end'],
                            ])
                          : context.tr("Lines {0}–{1} · Similarity {2}", [
                              hit['start'],
                              hit['end'],
                              hit['score'].toStringAsFixed(3),
                            ]),
                      style: geist(13, color: context.colors.muted),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      color: context.colors.mist,
                      padding: const EdgeInsets.all(12),
                      child: SelectableText(
                        hit['text'],
                        style: geist(
                          14,
                          mono: !hit['path'].endsWith('.md'),
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ],
    );
  }
}

Widget _heading(String text) =>
    Semantics(header: true, child: Text(text, style: geist(19, weight: 650)));

class _GuideList extends StatelessWidget {
  const _GuideList({
    required this.guides,
    required this.language,
    required this.open,
  });
  final List<Guide> guides;
  final String language;
  final void Function(String) open;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.panel,
    shape: RoundedRectangleBorder(
      borderRadius: smallRadius,
      side: BorderSide(color: context.colors.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, guide) in guides.indexed) ...[
          if (i > 0) Divider(height: 1, color: context.colors.line),
          _tile(context, guide),
        ],
      ],
    ),
  );

  Widget _tile(BuildContext context, Guide guide) {
    final text = guideText(guide, language);
    return ExpansionTile(
      // The English title identifies a guide in both languages.
      key: ValueKey('guide-${guide.en.title}'),
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(text.title, style: geist(16, weight: 600)),
      subtitle: Text(
        context.tr(guide.topic),
        style: geist(13, color: context.colors.muted),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedAlignment: Alignment.centerLeft,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final paragraph in text.body)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: copyableText(paragraph, style: geist(15, height: 1.5)),
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => open(guideLink(guide)),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text(context.tr("Full guide on GitHub")),
        ),
      ],
    );
  }
}
