import 'package:characters/characters.dart';
import 'package:jaspr/dom.dart' show div, span;
import 'package:jaspr/jaspr.dart' hide Text;
import 'package:universal_web/web.dart' as web;

import 'text.dart';
import 'values.dart';

/// Holds the value of a [TextField] so that other code can read or set it.
class TextEditingController extends ChangeNotifier {
  TextEditingController({String text = ''}) : _text = text;
  String _text;
  String get text => _text;
  set text(String value) {
    if (value == _text) return;
    _text = value;
    notifyListeners();
  }

  void clear() => text = '';
}

/// Moves the keyboard focus to the field or area it belongs to.
class FocusNode {
  web.HTMLElement? Function()? _node;
  void attach(web.HTMLElement? Function() node) => _node = node;
  void requestFocus() => _node?.call()?.focus();
  void dispose() => _node = null;
}

/// Label, hint and symbols of a field.
class InputDecoration {
  const InputDecoration({
    this.labelText,
    this.hintText,
    this.helperText,
    this.errorText,
    this.counterText,
    this.prefixIcon,
    this.suffixIcon,
  });
  final String? labelText, hintText, helperText, errorText, counterText;
  final Component? prefixIcon, suffixIcon;

  String? get name => labelText ?? hintText;

  /// Places [control] between the label and the notes below it.
  Component around(Component control, {String? counter}) => div(
    classes: errorText == null ? 'field' : 'field invalid',
    [
      if (labelText != null)
        span(
          classes: 'field-label',
          attributes: const {'aria-hidden': 'true'},
          [Component.text(labelText!)],
        ),
      div(classes: 'field-line', [?prefixIcon, control, ?suffixIcon]),
      if (errorText != null)
        span(
          classes: 'field-error',
          attributes: const {'role': 'alert'},
          [Component.text(errorText!)],
        )
      else if (helperText != null)
        span(classes: 'field-note', [Component.text(helperText!)]),
      if ((counterText ?? counter ?? '').isNotEmpty)
        span(classes: 'field-count', [Component.text(counterText ?? counter!)]),
    ],
  );
}

enum TextInputType { text, number, decimal, url }

/// One or more lines of text.
class TextField extends StatefulComponent {
  const TextField({
    super.key,
    this.controller,
    this.initialValue,
    this.decoration = const InputDecoration(),
    this.onChanged,
    this.onSubmitted,
    this.onKey,
    this.focusNode,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.obscureText = false,
    this.autocorrect = true,
    this.autofill,
    this.allow,
    this.keyboardType = TextInputType.text,
    this.style,
  });
  final TextEditingController? controller;
  final String? initialValue;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged, onSubmitted;

  /// Answers true when it handled the key.
  final bool Function(String key)? onKey;
  final FocusNode? focusNode;

  /// Counted in characters as people see them.
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final bool enabled, readOnly, autofocus, obscureText, autocorrect;

  /// The HTML autocomplete value, such as `current-password`.
  final String? autofill;

  /// Characters that do not match are left out.
  final RegExp? allow;
  final TextInputType keyboardType;
  final TextStyle? style;

  @override
  State<TextField> createState() => TextFieldState();
}

class TextFieldState extends State<TextField> {
  final node = GlobalNodeKey<web.HTMLElement>();
  late TextEditingController controller;
  bool composing = false;

  @override
  void initState() {
    super.initState();
    controller =
        component.controller ??
        TextEditingController(text: component.initialValue ?? '');
    controller.addListener(changed);
    component.focusNode?.attach(() => node.currentNode);
    context.binding.addPostFrameCallback(() {
      show();
      if (mounted && component.autofocus) node.currentNode?.focus();
    });
  }

  @override
  void didUpdateComponent(TextField oldComponent) {
    super.didUpdateComponent(oldComponent);
    component.focusNode?.attach(() => node.currentNode);
    final next = component.controller;
    if (next != null && next != controller) {
      controller.removeListener(changed);
      controller = next..addListener(changed);
      show();
    }
  }

  @override
  void dispose() {
    controller.removeListener(changed);
    if (component.controller == null) controller.dispose();
    super.dispose();
  }

  void changed() {
    show();
    if (mounted) setState(() {});
  }

  /// Write only a different value, so the cursor stays where it is.
  void show() {
    final field = node.currentNode;
    if (field == null) return;
    if (component.maxLines > 1) {
      field as web.HTMLTextAreaElement;
      if (field.value != controller.text) field.value = controller.text;
    } else {
      field as web.HTMLInputElement;
      if (field.value != controller.text) field.value = controller.text;
    }
  }

  void enter(String value) {
    var next = value;
    final allow = component.allow;
    if (allow != null) {
      next = allow.allMatches(next).map((match) => match[0]).join();
    }
    final limit = component.maxLength;
    if (limit != null && next.length > limit) {
      next = next.characters.take(limit).toString();
    }
    final before = controller.text;
    controller.text = next;
    show();
    if (next != before) component.onChanged?.call(next);
  }

  void input(web.Event event) {
    // An input method may still replace what it typed.
    if (composing) return;
    enter(
      component.maxLines > 1
          ? (node.currentNode! as web.HTMLTextAreaElement).value
          : (node.currentNode! as web.HTMLInputElement).value,
    );
  }

  void key(web.Event event) {
    event as web.KeyboardEvent;
    if (event.isComposing) return;
    if (component.onKey?.call(event.key) ?? false) {
      event.preventDefault();
    } else if (event.key == 'Enter' &&
        component.maxLines == 1 &&
        component.onSubmitted != null) {
      event.preventDefault();
      component.onSubmitted!(controller.text);
    }
  }

  @override
  Component build(BuildContext context) {
    final decoration = component.decoration;
    final limit = component.maxLength;
    final lines = component.maxLines;
    final control = Component.element(
      key: node,
      tag: lines > 1 ? 'textarea' : 'input',
      styles: component.style == null ? null : inline(component.style!.css),
      attributes: {
        'aria-label': ?decoration.name,
        'placeholder': ?decoration.hintText,
        if (lines > 1)
          'rows': '${component.minLines ?? lines}'
        else
          'type': component.obscureText
              ? 'password'
              : component.keyboardType == TextInputType.url
              ? 'url'
              : 'text',
        if (component.keyboardType == TextInputType.number)
          'inputmode': 'numeric',
        if (component.keyboardType == TextInputType.decimal)
          'inputmode': 'decimal',
        'autocomplete': component.autofill ?? 'off',
        if (!component.autocorrect) ...{
          'autocorrect': 'off',
          'autocapitalize': 'none',
          'spellcheck': 'false',
        },
        if (!component.enabled) 'disabled': '',
        if (component.readOnly) 'readonly': '',
        if (decoration.errorText != null) 'aria-invalid': 'true',
      },
      events: {
        'input': input,
        'keydown': key,
        'compositionstart': (_) => composing = true,
        'compositionend': (event) {
          composing = false;
          input(event);
        },
      },
    );
    return decoration.around(
      control,
      counter: limit == null
          ? null
          : '${controller.text.characters.length}/$limit',
    );
  }
}

class DropdownMenuItem<T> {
  const DropdownMenuItem({required this.value, required this.child});
  final T value;
  final Text child;
}

/// The select box of the browser.
class DropdownButton<T> extends StatefulComponent {
  const DropdownButton({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.decoration,
    this.isExpanded = false,
    this.style,
  });
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  /// The name for screen readers when no [decoration] shows one.
  final String? label;
  final InputDecoration? decoration;
  final bool isExpanded;
  final TextStyle? style;

  @override
  State<DropdownButton<T>> createState() => DropdownButtonState<T>();
}

class DropdownButtonState<T> extends State<DropdownButton<T>> {
  final node = GlobalNodeKey<web.HTMLSelectElement>();

  bool get enabled => component.onChanged != null && component.items.isNotEmpty;

  int get index =>
      component.items.indexWhere((item) => item.value == component.value);

  void show() {
    final field = node.currentNode;
    if (field != null && field.selectedIndex != index) {
      field.selectedIndex = index;
    }
  }

  void choose(int chosen) {
    component.onChanged?.call(component.items[chosen].value);
    // The owner decides. Without a new value the box shows the old one again.
    context.binding.addPostFrameCallback(show);
    if (mounted) setState(() {});
  }

  @override
  Component build(BuildContext context) {
    context.binding.addPostFrameCallback(show);
    final control = Component.element(
      key: node,
      tag: 'select',
      classes: component.isExpanded || component.decoration != null
          ? 'wide'
          : null,
      styles: component.style == null ? null : inline(component.style!.css),
      attributes: {
        'aria-label': ?component.label ?? component.decoration?.name,
        if (!enabled) 'disabled': '',
      },
      events: {'change': (_) => choose(node.currentNode!.selectedIndex)},
      children: [
        for (final (i, item) in component.items.indexed)
          Component.element(
            tag: 'option',
            attributes: {'value': '$i', if (i == index) 'selected': ''},
            children: [Component.text(item.child.data)],
          ),
      ],
    );
    return component.decoration?.around(control) ?? control;
  }
}

/// A checkbox or switch with its text. The whole line can be clicked.
class CheckboxListTile extends StatelessComponent {
  const CheckboxListTile({
    super.key,
    required this.value,
    required this.title,
    required this.onChanged,
    this.subtitle,
  });
  final bool value;
  final Component title;
  final Component? subtitle;
  final ValueChanged<bool>? onChanged;

  String? get role => null;

  @override
  Component build(BuildContext context) => Component.element(
    tag: 'label',
    classes: onChanged == null ? 'tile disabled' : 'tile',
    children: [
      div(classes: 'tile-text', [
        div(classes: 'tile-title', [title]),
        if (subtitle != null) div(classes: 'tile-note', [subtitle!]),
      ]),
      Component.element(
        tag: 'input',
        attributes: {
          'type': 'checkbox',
          'checked': '$value',
          'role': ?role,
          if (onChanged == null) 'disabled': '',
        },
        events: {
          'change': (event) {
            // The owner decides, and its next build shows the new state.
            (event.target! as web.HTMLInputElement).checked = value;
            onChanged?.call(!value);
          },
        },
      ),
    ],
  );
}

class SwitchListTile extends CheckboxListTile {
  const SwitchListTile({
    super.key,
    required super.value,
    required super.title,
    required super.onChanged,
    super.subtitle,
  });
  @override
  String get role => 'switch';
}

/// The date picker of the browser. An empty [value] means no date.
class DateField extends StatelessComponent {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label, value;
  final ValueChanged<String> onChanged;

  @override
  Component build(BuildContext context) =>
      InputDecoration(labelText: label).around(
        Component.element(
          tag: 'input',
          attributes: {
            'type': 'date',
            'aria-label': label,
            'max': '9999-12-31',
            'value': value,
          },
          events: {
            'change': (event) =>
                onChanged((event.target! as web.HTMLInputElement).value),
          },
        ),
      );
}
