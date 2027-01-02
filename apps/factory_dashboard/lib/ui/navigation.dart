import 'dart:async';

import 'package:jaspr/dom.dart' show div;
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/web.dart' as web;

import 'browser.dart';

class _Entry {
  _Entry(
    this.builder, {
    this.path,
    this.dialog = false,
    this.dismissible = true,
  });
  final ComponentBuilder builder;

  /// The address of a page. Dialogs and unnamed pages keep the current one.
  final String? path;
  final bool dialog, dismissible;
  final key = UniqueKey();
  final result = Completer<Object?>();
  final guards = <_PopScopeState>{};
  final focus = focusedElement();

  /// The address to restore when a named page closes.
  String? before;

  bool get canPop => guards.every((guard) => guard.component.canPop);
}

/// False when a dialog was open while its page disappeared.
extension Mounted on BuildContext {
  bool get mounted =>
      getElementForInheritedComponentOfExactType<_EntryScope>() != null;
}

class _EntryScope extends InheritedComponent {
  const _EntryScope({super.key, required this.entry, required super.child});
  final _Entry entry;
  @override
  bool updateShouldNotify(_EntryScope oldComponent) =>
      oldComponent.entry != entry;
}

/// Shows pages and dialogs on top of each other. The topmost one is active,
/// and the back button of the browser closes it.
class Navigator extends StatefulComponent {
  const Navigator({super.key, required this.start, required this.routes});

  /// The address when the dashboard opened.
  final String start;

  /// Builds the page for an address.
  final Component Function(BuildContext context, String path) routes;

  static NavigatorState of(BuildContext context) =>
      context.findAncestorStateOfType<NavigatorState>()!;
  static void pop<T>(BuildContext context, [T? result]) =>
      of(context).pop(result);
  static bool canPop(BuildContext context) => of(context).entries.length > 1;

  /// Opens a page, for example the account, without an address of its own.
  static Future<Object?> push(BuildContext context, ComponentBuilder page) =>
      of(context)._show(_Entry(page));

  static Future<Object?> pushNamed(BuildContext context, String path) {
    final state = of(context);
    return state._show(
      _Entry((context) => state.component.routes(context, path), path: path),
    );
  }

  static void replaceNamed(BuildContext context, String path) =>
      of(context)._replace(path);

  @override
  State<Navigator> createState() => NavigatorState();
}

class NavigatorState extends State<Navigator> {
  late final List<_Entry> entries = [_page(component.start)];
  StreamSubscription<void>? history;

  /// The browser has one extra history step that belongs to the open page or
  /// dialog. Going back uses it up.
  bool extraStep = false;

  _Entry _page(String path) =>
      _Entry((context) => component.routes(context, path), path: path);

  @override
  void initState() {
    super.initState();
    history = windowHistory().listen((_) => _wentBack());
  }

  @override
  void dispose() {
    history?.cancel();
    super.dispose();
  }

  Future<Object?> _show(_Entry entry) {
    final path = entry.path;
    if (path != null) entry.before = currentPath();
    setState(() => entries.add(entry));
    if (extraStep && path != null) replaceAddress(path);
    _keepStep();
    return entry.result.future;
  }

  void _replace(String path) {
    setState(() => entries[entries.length - 1] = _page(path));
    replaceAddress(path);
  }

  void pop([Object? result]) {
    if (entries.length < 2) return;
    final closed = entries.last;
    setState(entries.removeLast);
    closed.result.complete(result);
    if (closed.before != null) replaceAddress(closed.before!);
    context.binding.addPostFrameCallback(() {
      final focus = closed.focus;
      if (focus != null && focus.isConnected) focus.focus();
    });
  }

  void popToFirst() {
    while (entries.length > 1) {
      pop();
    }
  }

  /// Closes the active page or dialog unless it refuses. False means that
  /// there is nothing left to close.
  bool maybePop() {
    final top = entries.last;
    if (!top.canPop) {
      for (final guard in top.guards.toList()) {
        if (!guard.component.canPop) guard.component.onRefused?.call();
      }
      return true;
    }
    if (entries.length < 2) return false;
    pop();
    return true;
  }

  void _wentBack() {
    extraStep = false;
    if (maybePop()) {
      _keepStep();
    } else {
      leavePage();
    }
  }

  /// Adds the extra step while there is something to close.
  void _keepStep() {
    if (extraStep || entries.length < 2 && entries.last.canPop) return;
    extraStep = true;
    pushAddress(
      entries.skip(1).map((entry) => entry.path).nonNulls.lastOrNull ??
          currentPath(),
    );
  }

  @override
  Component build(BuildContext context) {
    final page = entries.lastIndexWhere((entry) => !entry.dialog);
    return Component.fragment([
      for (final (i, entry) in entries.indexed)
        _EntryScope(
          key: entry.key,
          entry: entry,
          child: entry.dialog
              ? Builder(builder: entry.builder)
              : div(
                  classes: 'page',
                  attributes: {if (i != page) 'hidden': ''},
                  [Builder(builder: entry.builder)],
                ),
        ),
    ]);
  }
}

/// Keeps the page or dialog open while [canPop] is false.
class PopScope extends StatefulComponent {
  const PopScope({
    super.key,
    required this.canPop,
    required this.child,
    this.onRefused,
  });
  final bool canPop;
  final Component child;

  /// Called instead of closing.
  final VoidCallback? onRefused;

  @override
  State<PopScope> createState() => _PopScopeState();
}

class _PopScopeState extends State<PopScope> {
  _Entry? entry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    entry?.guards.remove(this);
    entry = context.dependOnInheritedComponentOfExactType<_EntryScope>()?.entry;
    entry?.guards.add(this);
    _sync();
  }

  @override
  void didUpdateComponent(PopScope oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (oldComponent.canPop != component.canPop) _sync();
  }

  void _sync() =>
      context.findAncestorStateOfType<NavigatorState>()?._keepStep();

  @override
  void dispose() {
    entry?.guards.remove(this);
    super.dispose();
  }

  @override
  Component build(BuildContext context) => component.child;
}

/// Opens a [Dialog] or [AlertDialog] and completes when it is closed.
Future<T?> showDialog<T>({
  required BuildContext context,
  required ComponentBuilder builder,
  bool barrierDismissible = true,
}) async => await Navigator.of(
  context,
)._show(_Entry(builder, dialog: true, dismissible: barrierDismissible)) as T?;

/// The modal dialog element of the browser. It keeps the focus inside and
/// makes the page behind it inactive.
class Dialog extends StatefulComponent {
  const Dialog({
    super.key,
    required this.child,
    this.role = 'dialog',
    this.label,
  });
  final Component child;
  final String role;
  final String? label;

  @override
  State<Dialog> createState() => _DialogState();
}

class _DialogState extends State<Dialog> {
  final node = GlobalNodeKey<web.HTMLDialogElement>();
  bool pressedOutside = false, open = false;

  @override
  void initState() {
    super.initState();
    context.binding.addPostFrameCallback(() {
      if (mounted) show();
    });
  }

  void show() {
    final dialog = node.currentNode;
    if (dialog == null) return;
    if (!dialog.open) dialog.showModal();
    open = true;
  }

  void dismiss() {
    final entry = context
        .dependOnInheritedComponentOfExactType<_EntryScope>()
        ?.entry;
    final navigator = Navigator.of(context);
    if (entry != null && entry.dismissible && navigator.entries.last == entry) {
      navigator.maybePop();
    }
  }

  @override
  Component build(BuildContext context) => Component.element(
    key: node,
    tag: 'dialog',
    attributes: {
      'role': component.role,
      'aria-modal': 'true',
      'aria-label': ?component.label,
      // The browser sets this one. Without it here an update would remove it.
      if (open) 'open': '',
    },
    events: {
      // Escape. The navigator closes the dialog, not the browser.
      'cancel': (event) {
        if (event.target != node.currentNode) return;
        event.preventDefault();
        dismiss();
      },
      // A second Escape in a row cannot be prevented.
      'close': (event) {
        if (!mounted || event.target != node.currentNode) return;
        show();
        dismiss();
      },
      'pointerdown': (event) =>
          pressedOutside = event.target == node.currentNode,
      'click': (event) {
        if (pressedOutside && event.target == node.currentNode) dismiss();
      },
    },
    children: [
      div(classes: 'dialog', [component.child]),
    ],
  );
}

/// A dialog with title, content and actions.
class AlertDialog extends StatelessComponent {
  const AlertDialog({
    super.key,
    required this.title,
    required this.actions,
    this.content,
  });
  final Component title;
  final Component? content;
  final List<Component> actions;

  @override
  Component build(BuildContext context) => Dialog(
    role: 'alertdialog',
    child: div(classes: 'alert', [
      div(classes: 'alert-title', [title]),
      if (content != null) div(classes: 'alert-content', [content!]),
      div(classes: 'alert-actions', actions),
    ]),
  );
}

/// A short message at the bottom that disappears on its own.
void showNotice(BuildContext context, String message) {
  context.findAncestorStateOfType<NoticeHostState>()?.show(message);
}

class NoticeHost extends StatefulComponent {
  const NoticeHost({super.key, required this.child});
  final Component child;
  @override
  State<NoticeHost> createState() => NoticeHostState();
}

class NoticeHostState extends State<NoticeHost> {
  String? message;
  Timer? timer;

  void show(String next) {
    setState(() => message = next);
    timer?.cancel();
    timer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => message = null);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Component build(BuildContext context) => Component.fragment([
    component.child,
    div(
      classes: message == null ? 'notice' : 'notice shown',
      attributes: const {'role': 'status'},
      [if (message != null) Component.text(message!)],
    ),
  ]);
}
