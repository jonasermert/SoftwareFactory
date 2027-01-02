import 'package:jaspr/dom.dart' show button, div, span;
import 'package:jaspr/jaspr.dart';

import 'icons.dart';
import 'text.dart';
import 'values.dart';

/// Progress with a known [value] between 0 and 1, or running without one.
class LinearProgressIndicator extends StatelessComponent {
  const LinearProgressIndicator({
    super.key,
    this.value,
    this.color = const Color.theme('gold'),
    this.minHeight = 4,
  });
  final double? value;
  final Color color;
  final double minHeight;

  @override
  Component build(BuildContext context) {
    final part = value?.clamp(0, 1).toDouble();
    return div(
      classes: part == null ? 'progress running' : 'progress',
      styles: inline({'height': rem(minHeight)}),
      attributes: {
        'role': 'progressbar',
        if (part != null) ...{
          'aria-valuemin': '0',
          'aria-valuemax': '100',
          'aria-valuenow': '${(part * 100).round()}',
        },
      },
      [
        div(
          styles: inline({
            'background-color': color.css,
            if (part != null) 'width': '${(part * 100).toStringAsFixed(2)}%',
          }),
          const [],
        ),
      ],
    );
  }
}

/// One line with optional symbol, second line and action.
class ListTile extends StatelessComponent {
  const ListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.enabled = true,
    this.inset = 0,
  });
  final Component title;
  final Component? subtitle, leading, trailing;
  final VoidCallback? onTap;
  final bool selected, enabled;

  /// Space on both sides for a list that touches the edges of its box.
  final double inset;

  @override
  Component build(BuildContext context) {
    final content = [
      ?leading,
      div(classes: 'tile-text', [
        div(classes: 'tile-title', [title]),
        if (subtitle != null) div(classes: 'tile-note', [subtitle!]),
      ]),
    ];
    return div(
      classes: selected ? 'tile selected' : 'tile',
      styles: inset == 0 ? null : inline({'padding-inline': rem(inset)}),
      [
        if (onTap == null)
          div(classes: 'tile-main', content)
        else
          button(
            classes: 'tile-main tap',
            disabled: !enabled,
            attributes: {
              'type': 'button',
              if (selected) 'aria-current': 'true',
            },
            onClick: onTap,
            content,
          ),
        ?trailing,
      ],
    );
  }
}

/// A line that shows or hides the content below it.
class ExpansionTile extends StatefulComponent {
  const ExpansionTile({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.leading,
    this.tilePadding = EdgeInsets.zero,
    this.childrenPadding = EdgeInsets.zero,
    this.crossAxisAlignment = 'center',
  });
  final Component title;
  final Component? subtitle, leading;
  final List<Component> children;
  final EdgeInsets tilePadding, childrenPadding;
  final String crossAxisAlignment;

  @override
  State<ExpansionTile> createState() => _ExpansionTileState();
}

class _ExpansionTileState extends State<ExpansionTile> {
  bool open = false;

  @override
  Component build(BuildContext context) => div(classes: 'expansion', [
    button(
      classes: 'tile tap',
      styles: inline({'padding-inline': rem(component.tilePadding.left)}),
      attributes: {'type': 'button', 'aria-expanded': '$open'},
      onClick: () => setState(() => open = !open),
      [
        ?component.leading,
        div(classes: 'tile-text', [
          div(classes: 'tile-title', [component.title]),
          if (component.subtitle != null)
            div(classes: 'tile-note', [component.subtitle!]),
        ]),
        const Icon(Icons.expandMore),
      ],
    ),
    if (open)
      div(
        classes: 'col ${component.crossAxisAlignment}',
        styles: inline({'padding': component.childrenPadding.css}),
        component.children,
      ),
  ]);
}

/// A small number at the corner of [child].
class CountBadge extends StatelessComponent {
  const CountBadge({super.key, required this.count, required this.child});
  final int count;
  final Component child;

  @override
  Component build(BuildContext context) => span(classes: 'badge-place', [
    child,
    if (count > 0)
      span(classes: 'badge', [Component.text(count > 99 ? '99+' : '$count')]),
  ]);
}
