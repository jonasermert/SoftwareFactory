import 'package:jaspr/dom.dart' show div;
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/web.dart' as web;

/// What the pointer carries at the moment. The page has only one pointer.
Object? _dragged;

/// Lets the pointer carry [data] to a [DropArea].
class Draggable<T extends Object> extends StatefulComponent {
  const Draggable({super.key, required this.data, required this.child});
  final T data;
  final Component child;

  @override
  State<Draggable<T>> createState() => _DraggableState<T>();
}

class _DraggableState<T extends Object> extends State<Draggable<T>> {
  bool moving = false;

  @override
  Component build(BuildContext context) => div(
    classes: moving ? 'draggable moving' : 'draggable',
    attributes: const {'draggable': 'true'},
    events: {
      'dragstart': (event) {
        _dragged = component.data;
        // Firefox starts a drag only when it has content.
        (event as web.DragEvent).dataTransfer
          ?..setData('text/plain', '')
          ..effectAllowed = 'move';
        setState(() => moving = true);
      },
      'dragend': (_) {
        _dragged = null;
        if (mounted) setState(() => moving = false);
      },
    },
    [component.child],
  );
}

/// Accepts a [Draggable] when [accepts] agrees.
class DropArea<T extends Object> extends StatefulComponent {
  const DropArea({
    super.key,
    required this.accepts,
    required this.onDrop,
    required this.builder,
  });
  final bool Function(T) accepts;
  final ValueChanged<T> onDrop;
  final Component Function(BuildContext context, bool over) builder;

  /// Takes [data] when it has the right type and is welcome.
  void offer(Object data) {
    if (data is T && accepts(data)) onDrop(data);
  }

  @override
  State<DropArea<T>> createState() => _DropAreaState<T>();
}

class _DropAreaState<T extends Object> extends State<DropArea<T>> {
  bool over = false;

  T? get candidate {
    final data = _dragged;
    return data is T && component.accepts(data) ? data : null;
  }

  void highlight(bool next) {
    if (next != over) setState(() => over = next);
  }

  @override
  Component build(BuildContext context) => div(
    classes: 'drop-area',
    events: {
      'dragover': (event) {
        if (candidate == null) return;
        event.preventDefault();
        highlight(true);
      },
      'dragleave': (event) {
        // Moving onto a card inside the area also leaves its own element.
        final next = (event as web.DragEvent).relatedTarget;
        final area = event.currentTarget! as web.Element;
        if (next == null || !area.contains(next as web.Node)) highlight(false);
      },
      'drop': (event) {
        final data = candidate;
        highlight(false);
        if (data == null) return;
        event.preventDefault();
        component.onDrop(data);
      },
    },
    [component.builder(context, over)],
  );
}
