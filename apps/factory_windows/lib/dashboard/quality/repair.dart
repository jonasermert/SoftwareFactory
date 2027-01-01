import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';

class RepairPreview extends StatelessWidget {
  const RepairPreview({super.key, required this.data});
  final Map<String, dynamic> data;
  Widget code(String value, Color bg, Color fg) => Container(
    width: double.infinity,
    color: bg,
    padding: const EdgeInsets.all(10),
    child: SelectableText(
      value,
      style: geist(13, color: fg, mono: true, height: 1.55),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final base = data['baseline'];
    final edits = data['proposals'] as List;
    return Dialog(
      backgroundColor: context.colors.panel,
      shape: const RoundedRectangleBorder(borderRadius: smallRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr("Checking for repairs"),
                      style: geist(22, weight: 700),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr("Close"),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SelectableText(
                        context.tr("{0} · Line {1}", [
                          data["file"],
                          data["line"],
                        ]),
                        style: geist(14, mono: true, weight: 600),
                      ),
                      const SizedBox(height: 10),
                      code(
                        data['context'],
                        context.colors.ink,
                        context.colors.paper,
                      ),
                      const SizedBox(height: 12),
                      if (data['changes'] == null)
                        Text(
                          context.tr("No comparable git stand available."),
                          style: geist(13, color: context.colors.muted),
                        )
                      else ...[
                        if (base['changes'] != 0)
                          Text(
                            context.tr(
                              "The successful run included local changes. The comparison shows only the stored commit.",
                            ),
                            style: geist(13, color: context.colors.red),
                          ),
                        if (data['changes'] == '')
                          Text(
                            context.tr(
                              "File corresponds to the previous commit.",
                            ),
                          )
                        else
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(
                              context.tr("Changes since {0}", [
                                base["commit"].substring(0, 8),
                              ]),
                              style: geist(15, weight: 600),
                            ),
                            children: [
                              code(
                                data['changes'],
                                context.colors.mist,
                                context.colors.ink,
                              ),
                            ],
                          ),
                      ],
                      const Divider(),
                      if (edits.isEmpty)
                        Text(
                          context.tr(
                            "No clear proposal. Check the location in the editor.",
                          ),
                        )
                      else ...[
                        if (!data['file'].startsWith('lib/'))
                          Text(
                            context.tr(
                              "You change a test file. Check if the expected function is still being tested.",
                            ),
                            style: geist(
                              14,
                              color: context.colors.red,
                              height: 1.4,
                            ),
                          ),
                        Text(
                          context.tr(
                            "Each confirmation replaces exactly one line in the checkout and starts flutter {0} For the whole project.",
                            [data["mode"]],
                          ),
                          style: geist(14, height: 1.4),
                        ),
                        for (final edit in edits) ...[
                          const SizedBox(height: 16),
                          label(edit['label']),
                          const SizedBox(height: 8),
                          code(
                            '− ${edit["before"]}',
                            context.colors.red.withValues(alpha: .09),
                            context.colors.red,
                          ),
                          code(
                            '+ ${edit["after"]}',
                            context.colors.green.withValues(alpha: .09),
                            context.colors.green,
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed: () =>
                                  Navigator.pop(context, edit['token']),
                              icon: const Icon(Icons.check, size: 18),
                              label: Text(context.tr("Apply and check")),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
