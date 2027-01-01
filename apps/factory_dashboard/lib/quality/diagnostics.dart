import '../ui/ui.dart';
import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;

class Diagnostics extends StatefulComponent {
  const Diagnostics({
    super.key,
    required this.data,
    required this.blocked,
    this.canRerun = true,
    required this.onAction,
    required this.onCompare,
  });
  final _Map data;
  final bool blocked;
  final bool canRerun;
  final void Function(String, int, {String? editor, int? point}) onAction;
  final ValueChanged<String> onCompare;

  @override
  State<Diagnostics> createState() => _DiagnosticsState();
}

class _DiagnosticsState extends State<Diagnostics> {
  int index = 0;
  @override
  Component build(BuildContext context) {
    final findings = (component.data['findings'] as List).cast<_Map>();
    final item = findings[index];
    final locations = (item['locations'] as List).cast<_Map>();
    final old = component.data['baseline'] as _Map?;
    final disabled = component.blocked;
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: context.colors.paper,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: label(
                  context.tr("Diagnose  /  {0} of {1}", [
                    index + 1,
                    findings.length,
                  ]),
                ),
              ),
              if (findings.length > 1) ...[
                IconButton(
                  tooltip: context.tr("Back"),
                  onPressed: index == 0 ? null : () => setState(() => index--),
                  icon: const Icon(Icons.chevronLeft),
                ),
                IconButton(
                  tooltip: context.tr("Next"),
                  onPressed: index + 1 == findings.length
                      ? null
                      : () => setState(() => index++),
                  icon: const Icon(Icons.chevronRight),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item['category'],
            style: geist(17, weight: 700, color: context.colors.red),
          ),
          if (item['title'] != '')
            Text(item['title'], style: geist(15, weight: 600)),
          const SizedBox(height: 6),
          Text(item['hint'], style: geist(14, height: 1.45)),
          if (locations.isEmpty)
            Text(
              context.tr("No clear source in the protocol."),
              style: geist(13, color: context.colors.muted),
            ),
          for (final (i, p) in locations.indexed)
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${p["file"]}:${p["line"]}:${p["column"]}',
                  style: geist(13, mono: true),
                ),
                OutlinedButton(
                  onPressed: disabled
                      ? null
                      : () => component.onAction(
                          'repairPreview',
                          index,
                          point: i,
                        ),
                  child: Text(context.tr("Checking for repairs")),
                ),
                for (final e in const {
                  'idea64.exe': 'IntelliJ IDEA',
                  'Cursor.exe': 'Cursor',
                }.entries)
                  TextButton(
                    onPressed: disabled
                        ? null
                        : () => component.onAction(
                            'source',
                            index,
                            editor: e.key,
                            point: i,
                          ),
                    child: Text(e.value),
                  ),
              ],
            ),
          const Divider(),
          if (old != null) ...[
            Text(
              context.tr("Lastly · {0} · {1} s · Difference {2}{3} s{4}", [
                old["branch"],
                old["seconds"],
                old["delta"] >= 0 ? "+" : "",
                old["delta"],
                old["changes"] == 0 ? "" : context.tr(" · local changes"),
              ]),
              style: geist(13, color: context.colors.muted),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => component.onCompare(old['id']),
                child: Text(
                  context.tr("{0} Opening in the course", [
                    (old["commit"] as String).substring(0, 8),
                  ]),
                ),
              ),
            ),
          ] else
            Text(
              context.tr("No comparable successful run in the course."),
              style: geist(13, color: context.colors.muted),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              if (item['target'] != null)
                FilledButton.icon(
                  onPressed: disabled || !component.canRerun
                      ? null
                      : () => component.onAction('rerun', index),
                  icon: const Icon(Icons.replay, size: 18),
                  label: Text(context.tr("Just start this test")),
                ),
              OutlinedButton.icon(
                onPressed: disabled
                    ? null
                    : () => component.onAction('task', index),
                icon: const Icon(Icons.add, size: 18),
                label: Text(context.tr("Create task")),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
