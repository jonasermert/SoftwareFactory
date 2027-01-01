import 'package:jaspr/dom.dart' show div, path, span, svg;
import 'package:jaspr/jaspr.dart';

import 'values.dart';

/// Text with line breaks kept as written.
class Text extends StatelessComponent {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.overflow,
    this.textAlign,
    this.semanticsLabel,
  });
  final String data;
  final TextStyle? style;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final String? semanticsLabel;

  @override
  Component build(BuildContext context) => span(
    classes: overflow == null ? 'text' : 'text ellipsis',
    styles: inline({
      ...?style?.css,
      if (textAlign != null) 'text-align': textAlign!.name,
    }),
    attributes: semanticsLabel == null
        ? null
        : {'aria-label': semanticsLabel!, 'role': 'img'},
    [Component.text(data)],
  );
}

/// Two values are equal when they hold the same entries.
bool sameEntries<K, V>(Map<K, V>? a, Map<K, V>? b) =>
    identical(a, b) ||
    a != null &&
        b != null &&
        a.length == b.length &&
        a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);

/// Names a region for screen readers, or turns text into a heading.
class Semantics extends StatelessComponent {
  const Semantics({
    super.key,
    required this.child,
    this.label,
    this.headingLevel,
    this.liveRegion = false,
  });
  final Component child;
  final String? label;
  final int? headingLevel;
  final bool liveRegion;

  @override
  Component build(BuildContext context) {
    if (headingLevel != null) {
      return Component.element(tag: 'h$headingLevel', children: [child]);
    }
    return div(
      classes: 'region',
      attributes: {
        if (liveRegion) 'role': 'status' else 'role': 'group',
        'aria-label': ?label,
      },
      [child],
    );
  }
}

/// The browser shows [message] when the pointer rests on [child].
class Tooltip extends StatelessComponent {
  const Tooltip({super.key, required this.message, required this.child});
  final String message;
  final Component child;

  @override
  Component build(BuildContext context) =>
      Component.wrapElement(attributes: {'title': message}, child: child);
}

/// The outline of a Material symbol. See icons.dart.
class IconData {
  const IconData(this.paths);
  final List<String> paths;
}

class Icon extends StatelessComponent {
  const Icon(this.icon, {super.key, this.size, this.color, this.semanticLabel});
  final IconData icon;

  /// Without a size the surroundings decide.
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Component build(BuildContext context) => svg(
    classes: 'icon',
    viewBox: '0 0 24 24',
    styles: inline({
      if (size != null) ...{'width': rem(size!), 'height': rem(size!)},
      if (color != null) 'color': color!.css,
    }),
    attributes: semanticLabel == null
        ? {'aria-hidden': 'true'}
        : {'role': 'img', 'aria-label': semanticLabel!},
    [for (final outline in icon.paths) path(d: outline, const [])],
  );
}
