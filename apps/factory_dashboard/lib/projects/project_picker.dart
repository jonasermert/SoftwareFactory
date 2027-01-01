import '../appearance/translations.dart';

import 'package:material_ui/material_ui.dart';

typedef _Project = Map<String, dynamic>;

List<_Project> matchingProjects(List<_Project> projects, String query) {
  String compact(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final needle = compact(query);
  return projects
      .where(
        (p) => [
          'key',
          'repository',
          'name',
          'type',
        ].any((field) => compact(p[field] ?? '').contains(needle)),
      )
      .toList()
    ..sort((a, b) => (a['key'] as String).compareTo(b['key']));
}

class ProjectPicker extends StatelessWidget {
  const ProjectPicker({
    super.key,
    required this.projects,
    required this.selected,
    required this.onChanged,
    this.allowAll = false,
  });
  final List<_Project> projects;
  final String? selected;
  final ValueChanged<String?> onChanged;
  final bool allowAll;

  @override
  Widget build(BuildContext context) {
    if (projects.length <= 6) {
      return Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final key in [
            if (allowAll) null,
            ...projects.map((p) => p['key'] as String),
          ])
            ChoiceChip(
              label: Text(key ?? context.tr("All")),
              selected: key == selected,
              onSelected: (_) => onChanged(key),
            ),
        ],
      );
    }
    return OutlinedButton.icon(
      icon: const Icon(Icons.search),
      label: Text(
        selected ?? context.tr("All projects ({0})", [projects.length]),
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: () async {
        var query = '';
        final key = await showDialog<String>(
          context: context,
          builder: (dialog) => StatefulBuilder(
            builder: (context, refresh) {
              final hits = matchingProjects(projects, query);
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
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            labelText: context.tr("Find project"),
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (v) => refresh(() => query = v),
                          onSubmitted: (value) {
                            final matches = matchingProjects(projects, value);
                            if (matches.length == 1) {
                              Navigator.pop(dialog, matches.single['key']);
                            }
                          },
                        ),
                      ),
                      if (allowAll && query.isEmpty)
                        ListTile(
                          title: Text(context.tr("All projects")),
                          onTap: () => Navigator.pop(dialog, ''),
                        ),
                      Expanded(
                        child: hits.isEmpty
                            ? Center(child: Text(context.tr("No hits")))
                            : ListView.builder(
                                itemCount: hits.length,
                                itemBuilder: (_, index) {
                                  final p = hits[index];
                                  return ListTile(
                                    selected: p['key'] == selected,
                                    title: Text(p['key']),
                                    subtitle: Text(p['repository'] ?? p['key']),
                                    onTap: () =>
                                        Navigator.pop(dialog, p['key']),
                                  );
                                },
                              ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: Text(context.tr("Cancel")),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
        if (context.mounted && key != null) onChanged(key.isEmpty ? null : key);
      },
    );
  }
}
