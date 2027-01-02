import 'dart:async';

import 'package:jaspr/dom.dart' show div, hr;
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/web.dart' as web;

import 'browser.dart';
import 'values.dart';

enum MainAxisSize { min, max }

enum MainAxisAlignment { start, end }

enum CrossAxisAlignment { start, end, center, stretch }

enum WrapAlignment {
  start('flex-start'),
  center('center'),
  spaceBetween('space-between');

  const WrapAlignment(this.css);
  final String css;
}

enum WrapCrossAlignment { start, center }

/// Children below each other.
class Column extends StatelessComponent {
  const Column({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.mainAxisAlignment = MainAxisAlignment.start,
  });
  final List<Component> children;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;

  @override
  Component build(BuildContext context) => div(
    classes:
        'col ${crossAxisAlignment.name}'
        '${mainAxisAlignment == MainAxisAlignment.end ? ' main-end' : ''}',
    children,
  );
}

/// Children next to each other on one line.
class Row extends StatelessComponent {
  const Row({
    super.key,
    required this.children,
    this.mainAxisSize = MainAxisSize.max,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });
  final List<Component> children;
  final MainAxisSize mainAxisSize;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Component build(BuildContext context) => div(
    classes:
        'row ${crossAxisAlignment.name}'
        '${mainAxisSize == MainAxisSize.min ? ' fit' : ''}',
    children,
  );
}

/// Children next to each other that continue on the next line.
class Wrap extends StatelessComponent {
  const Wrap({
    super.key,
    required this.children,
    this.spacing = 0,
    this.runSpacing = 0,
    this.alignment = WrapAlignment.start,
    this.crossAxisAlignment = WrapCrossAlignment.start,
  });
  final List<Component> children;
  final double spacing, runSpacing;
  final WrapAlignment alignment;
  final WrapCrossAlignment crossAxisAlignment;

  @override
  Component build(BuildContext context) => div(
    classes:
        'wrap ${crossAxisAlignment.name}'
        '${alignment == WrapAlignment.spaceBetween ? ' between' : ''}',
    styles: inline({
      if (spacing != 0 || runSpacing != 0)
        'gap': '${rem(runSpacing)} ${rem(spacing)}',
      if (alignment == WrapAlignment.center) 'justify-content': alignment.css,
    }),
    children,
  );
}

/// Takes the free space of a [Row].
class Expanded extends StatelessComponent {
  const Expanded({super.key, required this.child, this.flex = 1});
  final Component child;
  final int flex;

  @override
  Component build(BuildContext context) => div(
    classes: 'expanded',
    styles: flex == 1 ? null : inline({'flex-grow': '$flex'}),
    [child],
  );
}

/// May shrink, but takes no more space than it needs.
class Flexible extends StatelessComponent {
  const Flexible({super.key, required this.child});
  final Component child;

  @override
  Component build(BuildContext context) => div(classes: 'flexible', [child]);
}

class Spacer extends StatelessComponent {
  const Spacer({super.key});
  @override
  Component build(BuildContext context) => div(classes: 'expanded', const []);
}

/// A fixed size, or a gap when it has no child.
class SizedBox extends StatelessComponent {
  const SizedBox({super.key, this.width, this.height, this.child});
  final double? width, height;
  final Component? child;

  @override
  Component build(BuildContext context) => div(
    classes: child == null ? 'gap' : 'sized',
    styles: inline(sizeCss(width, height)),
    [?child],
  );
}

class Padding extends StatelessComponent {
  const Padding({super.key, required this.padding, required this.child});
  final EdgeInsets padding;
  final Component child;

  @override
  Component build(BuildContext context) =>
      div(classes: 'pad', styles: inline({'padding': padding.css}), [child]);
}

class Align extends StatelessComponent {
  const Align({super.key, required this.alignment, required this.child});
  final Alignment alignment;
  final Component child;

  @override
  Component build(BuildContext context) => div(
    classes: 'align',
    styles: inline({
      'justify-content': alignment.horizontal,
      'align-items': alignment.vertical,
    }),
    [child],
  );
}

class Center extends StatelessComponent {
  const Center({super.key, required this.child});
  final Component child;

  @override
  Component build(BuildContext context) =>
      Align(alignment: Alignment.center, child: child);
}

class ConstrainedBox extends StatelessComponent {
  const ConstrainedBox({
    super.key,
    required this.constraints,
    required this.child,
  });
  final BoxConstraints constraints;
  final Component child;

  @override
  Component build(BuildContext context) =>
      div(classes: 'bounded', styles: inline(constraints.css), [child]);
}

/// A box with background, border, padding and margin.
class Container extends StatelessComponent {
  const Container({
    super.key,
    this.child,
    this.width,
    this.height,
    this.color,
    this.padding,
    this.margin,
    this.decoration,
    this.alignment,
    this.constraints,
  });
  final Component? child;
  final double? width, height;
  final Color? color;
  final EdgeInsets? padding, margin;
  final BoxDecoration? decoration;
  final Alignment? alignment;
  final BoxConstraints? constraints;

  @override
  Component build(BuildContext context) => div(
    classes: alignment == null ? 'box' : 'box align',
    styles: inline({
      ...sizeCss(width, height),
      ...?constraints?.css,
      if (padding != null) 'padding': padding!.css,
      if (margin != null) 'margin': margin!.css,
      if (color != null) 'background-color': color!.css,
      ...?decoration?.css,
      if (alignment != null) ...{
        'justify-content': alignment!.horizontal,
        'align-items': alignment!.vertical,
      },
    }),
    [?child],
  );
}

class Divider extends StatelessComponent {
  const Divider({super.key, this.height = 16});

  /// Space taken by the line, including the margin above and below.
  final double height;

  @override
  Component build(BuildContext context) =>
      hr(styles: inline({'margin': '${rem((height - 1) / 2)} 0'}));
}

enum Axis { horizontal, vertical }

/// Lets code move a [ScrollArea] to a position.
class ScrollController {
  web.Element? Function()? _node;
  bool get hasClients => _node?.call() != null;
  void toTop() => _node?.call()?.scrollTop = 0;
  void toEnd() {
    final node = _node?.call();
    if (node != null) node.scrollTop = node.scrollHeight;
  }

  void dispose() => _node = null;
}

/// Content that scrolls when it is larger than its place.
class ScrollArea extends StatefulComponent {
  const ScrollArea({
    super.key,
    required this.child,
    this.padding,
    this.controller,
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
  });
  final Component child;
  final EdgeInsets? padding;
  final ScrollController? controller;
  final Axis scrollDirection;

  /// Start at the end of the content.
  final bool reverse;

  @override
  State<ScrollArea> createState() => _ScrollAreaState();
}

class _ScrollAreaState extends State<ScrollArea> {
  final node = GlobalNodeKey<web.Element>();

  @override
  void initState() {
    super.initState();
    component.controller?._node = () => node.currentNode;
    if (component.reverse) {
      context.binding.addPostFrameCallback(() {
        final element = node.currentNode;
        if (element != null) element.scrollLeft = element.scrollWidth;
      });
    }
  }

  @override
  Component build(BuildContext context) => div(
    key: node,
    classes: component.scrollDirection == Axis.horizontal
        ? 'scroll horizontal'
        : 'scroll',
    styles: component.padding == null
        ? null
        : inline({'padding': component.padding!.css}),
    [component.child],
  );
}

/// A scrolling list. All children stay in the document, so the browser can
/// search them.
class ListView extends StatelessComponent {
  const ListView({
    super.key,
    required this.children,
    this.padding,
    this.controller,
  });
  factory ListView.builder({
    required int itemCount,
    required Component Function(BuildContext, int) itemBuilder,
  }) => ListView(
    children: [
      for (var i = 0; i < itemCount; i++)
        Builder(builder: (context) => itemBuilder(context, i)),
    ],
  );
  final List<Component> children;
  final EdgeInsets? padding;
  final ScrollController? controller;

  @override
  Component build(BuildContext context) => ScrollArea(
    controller: controller,
    padding: padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Rebuilds its content when the available width changes.
class LayoutBuilder extends StatefulComponent {
  const LayoutBuilder({super.key, required this.builder});
  final Component Function(BuildContext context, ({double maxWidth}) space)
  builder;

  @override
  State<LayoutBuilder> createState() => _LayoutBuilderState();
}

class _LayoutBuilderState extends State<LayoutBuilder> {
  final node = GlobalNodeKey<web.Element>();
  void Function()? stop;
  double? width;

  @override
  void initState() {
    super.initState();
    context.binding.addPostFrameCallback(() {
      final element = node.currentNode;
      if (!mounted || element == null) return;
      measured(element.clientWidth.toDouble());
      stop = observeWidth(element, measured);
    });
  }

  void measured(double next) {
    if (!mounted || next == width || next == 0) return;
    setState(() => width = next);
  }

  @override
  void dispose() {
    stop?.call();
    super.dispose();
  }

  @override
  Component build(BuildContext context) => div(key: node, classes: 'measured', [
    component.builder(context, (maxWidth: width ?? Viewport.widthOf(context))),
  ]);
}

/// Publishes the size of the browser window.
class Viewport extends StatefulComponent {
  const Viewport({super.key, required this.child, this.size});
  final Component child;

  /// Fixed size for tests without a browser.
  final ({double width, double height})? size;

  static ({double width, double height}) _of(BuildContext context) =>
      context.dependOnInheritedComponentOfExactType<_ViewportSize>()?.size ??
      windowSize();
  static double widthOf(BuildContext context) => _of(context).width;
  static double heightOf(BuildContext context) => _of(context).height;

  @override
  State<Viewport> createState() => _ViewportState();
}

class _ViewportState extends State<Viewport> {
  late var size = component.size ?? windowSize();
  StreamSubscription<void>? resize;

  @override
  void initState() {
    super.initState();
    if (component.size == null) {
      resize = windowResizes().listen((_) {
        final next = windowSize();
        if (next != size) setState(() => size = next);
      });
    }
  }

  @override
  void didUpdateComponent(Viewport oldComponent) {
    super.didUpdateComponent(oldComponent);
    size = component.size ?? size;
  }

  @override
  void dispose() {
    resize?.cancel();
    super.dispose();
  }

  @override
  Component build(BuildContext context) =>
      component.size == null &&
          context.dependOnInheritedComponentOfExactType<_ViewportSize>() != null
      ? component.child
      : _ViewportSize(size: size, child: component.child);
}

class _ViewportSize extends InheritedComponent {
  const _ViewportSize({required this.size, required super.child});
  final ({double width, double height}) size;
  @override
  bool updateShouldNotify(_ViewportSize oldComponent) =>
      oldComponent.size != size;
}
