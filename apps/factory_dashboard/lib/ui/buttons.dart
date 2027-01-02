import 'package:jaspr/dom.dart' show button, div, span;
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/web.dart' as web;

import 'browser.dart';
import 'icons.dart';
import 'text.dart';
import 'values.dart';

/// Shared by the three button looks. A button without [onPressed] is disabled.
abstract class _Button extends StatelessComponent {
  const _Button({super.key, required this.onPressed, this.child, this.icon});
  final VoidCallback? onPressed;
  final Component? child, icon;

  String get look;
  bool get iconAtEnd => false;

  @override
  Component build(BuildContext context) => button(
    classes: 'button $look',
    disabled: onPressed == null,
    attributes: const {'type': 'button'},
    onClick: onPressed,
    [if (!iconAtEnd) ?icon, ?child, if (iconAtEnd) ?icon],
  );
}

class TextButton extends _Button {
  const TextButton({super.key, required super.onPressed, required super.child});
  const TextButton.icon({
    super.key,
    required super.onPressed,
    required super.icon,
    required Component label,
  }) : super(child: label);
  @override
  String get look => 'plain';
}

class FilledButton extends _Button {
  const FilledButton({
    super.key,
    required super.onPressed,
    required super.child,
  });
  const FilledButton.icon({
    super.key,
    required super.onPressed,
    required super.icon,
    required Component label,
  }) : super(child: label);
  @override
  String get look => 'filled';
}

class OutlinedButton extends _Button {
  const OutlinedButton({
    super.key,
    required super.onPressed,
    required super.child,
  }) : iconAtEnd = false;
  const OutlinedButton.icon({
    super.key,
    required super.onPressed,
    required super.icon,
    required Component label,
    this.iconAtEnd = false,
  }) : super(child: label);
  @override
  final bool iconAtEnd;
  @override
  String get look => 'outlined';
}

/// A symbol without visible text. [tooltip] is its name.
class IconButton extends StatelessComponent {
  const IconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final Component icon;
  final VoidCallback? onPressed;

  @override
  Component build(BuildContext context) => button(
    classes: 'button symbol',
    disabled: onPressed == null,
    attributes: {'type': 'button', 'title': tooltip, 'aria-label': tooltip},
    onClick: onPressed,
    [icon],
  );
}

/// Content that acts as a button without looking like one.
class InkWell extends StatelessComponent {
  const InkWell({super.key, required this.onTap, required this.child});
  final VoidCallback? onTap;
  final Component child;

  @override
  Component build(BuildContext context) => button(
    classes: 'tap',
    disabled: onTap == null,
    attributes: const {'type': 'button'},
    onClick: onTap,
    [child],
  );
}

/// A filter that is on or off.
class ChoiceChip extends StatelessComponent {
  const ChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });
  final Component label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Component build(BuildContext context) => button(
    classes: selected ? 'chip selected' : 'chip',
    disabled: onSelected == null,
    attributes: {
      'type': 'button',
      'role': 'checkbox',
      'aria-checked': '$selected',
    },
    onClick: onSelected == null ? null : () => onSelected!(!selected),
    [label],
  );
}

typedef FilterChip = ChoiceChip;

class PopupMenuItem<T> {
  const PopupMenuItem({
    required this.value,
    required this.child,
    this.enabled = true,
  });
  final T value;
  final Component child;
  final bool enabled;
}

/// A button that opens a menu with actions.
class PopupMenuButton<T> extends StatefulComponent {
  const PopupMenuButton({
    super.key,
    required this.itemBuilder,
    required this.onSelected,
    required this.tooltip,
    this.icon,
    this.enabled = true,
  });
  final List<PopupMenuItem<T>> Function(BuildContext) itemBuilder;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final Component? icon;
  final bool enabled;

  @override
  State<PopupMenuButton<T>> createState() => _PopupMenuButtonState<T>();
}

class _PopupMenuButtonState<T> extends State<PopupMenuButton<T>> {
  final opener = GlobalNodeKey<web.HTMLElement>();
  final menu = GlobalNodeKey<web.HTMLElement>();
  bool open = false;
  Map<String, String> place = const {};

  void toggle() {
    if (open) return close();
    final button = opener.currentNode;
    if (button != null) {
      final box = button.getBoundingClientRect();
      final window = windowSize();
      final below = window.height - box.bottom;
      // The menu opens towards the larger part of the window.
      place = {
        if (box.left > window.width / 2)
          'right': '${window.width - box.right}px'
        else
          'left': '${box.left}px',
        if (below < 240 && box.top > below) ...{
          'bottom': '${window.height - box.top}px',
          'max-height': '${box.top - 8}px',
        } else ...{
          'top': '${box.bottom}px',
          'max-height': '${below - 8}px',
        },
      };
    }
    setState(() => open = true);
    context.binding.addPostFrameCallback(() {
      final node = menu.currentNode;
      if (node == null) return;
      node.showPopover();
      move(0);
    });
  }

  void close() {
    if (!mounted || !open) return;
    setState(() => open = false);
    opener.currentNode?.focus();
  }

  List<web.HTMLElement> get entries {
    final found = menu.currentNode?.querySelectorAll('button:not([disabled])');
    return [
      for (var i = 0; i < (found?.length ?? 0); i++)
        found!.item(i)! as web.HTMLElement,
    ];
  }

  void move(int step) {
    final items = entries;
    if (items.isEmpty) return;
    final now = items.indexWhere((item) => item == focusedElement());
    items[now < 0 ? 0 : (now + step) % items.length].focus();
  }

  void key(web.Event event) {
    final step = switch ((event as web.KeyboardEvent).key) {
      'ArrowDown' => 1,
      'ArrowUp' => -1,
      'Escape' || 'Tab' => 0,
      _ => null,
    };
    if (step == null) return;
    event.preventDefault();
    event.stopPropagation();
    step == 0 ? close() : move(step);
  }

  @override
  Component build(BuildContext context) => span(classes: 'menu-place', [
    button(
      key: opener,
      classes: 'button symbol',
      disabled: !component.enabled,
      attributes: {
        'type': 'button',
        'title': component.tooltip,
        'aria-label': component.tooltip,
        'aria-haspopup': 'menu',
        'aria-expanded': '$open',
      },
      onClick: toggle,
      [component.icon ?? const Icon(Icons.moreVert)],
    ),
    if (open)
      div(
        key: menu,
        classes: 'menu',
        styles: inline(place),
        attributes: const {'role': 'menu', 'popover': 'auto'},
        events: {
          'keydown': key,
          'toggle': (event) {
            // A click next to the menu closes the popover in the browser.
            final node = menu.currentNode;
            if (node != null && !node.matches(':popover-open')) close();
          },
        },
        [
          for (final item in component.itemBuilder(context))
            button(
              disabled: !item.enabled,
              attributes: const {'type': 'button', 'role': 'menuitem'},
              onClick: () {
                close();
                component.onSelected(item.value);
              },
              [item.child],
            ),
        ],
      ),
  ]);
}
