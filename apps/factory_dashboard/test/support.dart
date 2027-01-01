import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:factory_dashboard/appearance/appearance.dart';
import 'package:factory_dashboard/ui/ui.dart';
import 'package:jaspr/jaspr.dart' as jaspr;
import 'package:jaspr_test/jaspr_test.dart' hide find;
import 'package:jaspr_test/jaspr_test.dart' as plain show find;
// ignore: implementation_imports
import 'package:jaspr_test/src/binding.dart';
import 'package:meta/meta.dart';
import 'package:universal_web/web.dart' as web;

export 'package:factory_dashboard/ui/ui.dart';
export 'package:jaspr_test/jaspr_test.dart'
    hide ComponentTester, find, testComponents;

/// Runs [body] on the Dart VM with a clock that only moves in [Tester.pump].
@isTest
void testDashboard(
  String name,
  Future<void> Function(Tester tester) body, {
  Object? skip,
}) => test(name, skip: skip, () {
  final clock = FakeAsync();
  final binding = TestComponentsBinding('/', true);
  Object? error;
  StackTrace? trace;
  var done = false;
  clock.run((_) {
    runZonedGuarded(
      () async {
        await binding.runTest(() => body(Tester._(binding, clock)));
        done = true;
      },
      (e, s) {
        error ??= e;
        trace ??= s;
      },
    );
    for (var i = 0; i < 1000 && !done && error == null; i++) {
      clock.flushMicrotasks();
    }
  });
  if (error != null) Error.throwWithStackTrace(error!, trace!);
  if (!done) fail('The test waits for something that never happens.');
});

/// The frame every page needs, with a fixed window size.
class TestApp extends StatelessComponent {
  const TestApp({super.key, required this.home});
  final Component home;

  @override
  Component build(BuildContext context) => FactoryAppearance(
    child: NoticeHost(
      child: Navigator(start: '/', routes: (_, _) => home),
    ),
  );
}

class _Window extends StatefulComponent {
  const _Window(this.tester, this.child);
  final Tester tester;
  final Component child;
  @override
  State<_Window> createState() => _WindowState();
}

class _WindowState extends State<_Window> {
  @override
  void initState() {
    super.initState();
    component.tester._window = this;
  }

  late Component child = component.child;

  void show(Component next) => setState(() => child = next);
  void resize() => setState(() {});

  @override
  Component build(BuildContext context) =>
      Viewport(size: component.tester._size, child: child);
}

class Tester {
  Tester._(this.binding, this._clock);
  final TestComponentsBinding binding;
  final FakeAsync _clock;
  ({double width, double height}) _size = (width: 800, height: 600);
  _WindowState? _window;

  /// Shows [component], or updates what is already there.
  Future<void> show(Component component) async {
    final window = _window;
    if (window == null) {
      binding.attachRootComponent(_Window(this, component));
    } else {
      window.show(component);
    }
    await pump();
  }

  Future<void> resize(double width, [double height = 1000]) async {
    _size = (width: width, height: height);
    _window?.resize();
    await pump();
  }

  /// Lets [time] pass and every step that is due run.
  Future<void> pump([Duration time = Duration.zero]) {
    _clock.elapse(time);
    for (var i = 0; i < 20; i++) {
      _clock.flushMicrotasks();
    }
    return Future.value();
  }

  T component<T extends Component>(Finder finder) =>
      _only(finder).component as T;

  Element _only(Finder finder) {
    final found = finder.evaluate().toList();
    if (found.length != 1) {
      throw StateError('$finder matches ${found.length} components');
    }
    return found.single;
  }

  /// The node with a handler for [event] that [element] lies in or contains.
  Map<String, EventCallback>? _handlers(Element element, String event) {
    Map<String, EventCallback>? of(Element e) {
      final node = e is DomElement ? e.renderObject : null;
      if (node is! TestRenderElement) return null;
      if (node.attributes?.containsKey('disabled') ?? false) return const {};
      return node.events?.containsKey(event) ?? false ? node.events : null;
    }

    Map<String, EventCallback>? below(Element e) {
      var found = of(e);
      e.visitChildren((child) => found ??= below(child));
      return found;
    }

    var found = below(element);
    if (found != null) return found;
    element.visitAncestorElements((e) {
      found = of(e);
      return found == null;
    });
    return found;
  }

  /// Presses a button, a line or a box. Nothing happens when it is disabled.
  Future<void> tap(Finder finder) async {
    final element = _only(finder);
    final box = _box(element);
    if (box != null) {
      box.onChanged?.call(!box.value);
    } else {
      _handlers(element, 'click')?['click']?.call(web.Event('click'));
    }
    await pump();
  }

  /// A checkbox or switch reads its state from the browser, so call it here.
  CheckboxListTile? _box(Element element) {
    final own = element.component;
    if (own is CheckboxListTile) return own;
    CheckboxListTile? found;
    element.visitAncestorElements((e) {
      if (e.component case final CheckboxListTile box) found = box;
      return found == null;
    });
    return found;
  }

  Future<void> enterText(Finder finder, String text) async {
    StatefulElement? field;
    void search(Element element) {
      if (field != null) return;
      if (element is StatefulElement && element.state is TextFieldState) {
        field = element;
      } else {
        element.visitChildren(search);
      }
    }

    final start = _only(finder);
    search(start);
    final state = field?.state as TextFieldState?;
    if (state == null) throw StateError('$finder is not a field');
    if (!state.component.enabled || state.component.readOnly) return;
    _field = state;
    state.enter(text);
    await pump();
  }

  TextFieldState? _field;

  /// Presses Enter in [finder], or in the field that was filled in last.
  Future<void> submit([Finder? finder]) async {
    final field = finder == null
        ? _field
        : (_only(finder) as StatefulElement).state as TextFieldState;
    if (field == null || !field.mounted) throw StateError('No active field');
    field.component.onSubmitted?.call(field.controller.text);
    await pump();
  }

  /// Drops the card with [from] on the lane [to].
  Future<void> drag(Finder from, Finder to) async {
    Draggable<Object>? card;
    _only(from).visitAncestorElements((e) {
      if (e.component case final Draggable<Object> found) card = found;
      return card == null;
    });
    void drop(Element e) {
      final area = e.component;
      if (area is DropArea) {
        (e as StatefulElement).state;
        area.offer(card!.data);
      } else {
        e.visitChildren(drop);
      }
    }

    drop(_only(to));
    await pump();
  }

  /// The back button of the browser. False when it leaves the dashboard.
  Future<bool> goBack() async {
    final navigators = plain.find.byType(Navigator).evaluate();
    final state = (navigators.single as StatefulElement).state;
    final closed = (state as NavigatorState).maybePop();
    await pump();
    return closed;
  }

  List<jaspr.DomComponent> _around(Finder finder) {
    final nodes = <jaspr.DomComponent>[];
    _only(finder).visitAncestorElements((e) {
      if (e.component case final jaspr.DomComponent node) nodes.add(node);
      return true;
    });
    return nodes;
  }

  Map<String, String> stylesOf(Finder finder) =>
      (component(finder) as jaspr.DomComponent).styles?.properties ?? const {};

  /// The HTML elements that [finder] lies in.
  List<String> tagsAround(Finder finder) => [
    for (final node in _around(finder)) node.tag,
  ];

  /// What screen readers are told about the surroundings of [finder].
  List<String> rolesAround(Finder finder) => [
    for (final node in _around(finder)) ?node.attributes?['role'],
  ];

  /// Everything readable, from top to bottom.
  List<String> texts() => [
    for (final e in see.byType(Text).evaluate()) (e.component as Text).data,
  ];

  /// Picks [label] in the dropdown that [finder] shows.
  Future<void> choose(Finder finder, String label) async {
    final start = _only(finder);
    StatefulElement? box;
    bool check(Element element) {
      if (element is StatefulElement && element.state is DropdownButtonState) {
        box = element;
      }
      return box == null;
    }

    void search(Element element) {
      if (check(element)) element.visitChildren(search);
    }

    search(start);
    if (box == null) start.visitAncestorElements(check);
    if (box == null) throw StateError('$finder is not a dropdown');
    final state = box!.state as DropdownButtonState;
    if (!state.enabled) return;
    final index = state.component.items.indexWhere(
      (item) => item.child.data == label,
    );
    if (index < 0) throw StateError('No option $label');
    state.choose(index);
    await pump();
  }
}

/// Finds what a person can read or use, unlike hidden pages and options.
class DashboardFinders {
  const DashboardFinders();

  static bool _visible(Element element) {
    var visible = true;
    bool check(Element e) {
      final node = e is DomElement ? e.component : null;
      final attributes = switch (node) {
        final jaspr.DomComponent dom => dom.attributes,
        _ => null,
      };
      final option = node is jaspr.DomComponent && node.tag == 'option';
      if (attributes?.containsKey('hidden') ?? false) visible = false;
      if (option && !attributes!.containsKey('selected')) visible = false;
      return visible;
    }

    check(element);
    if (visible) element.visitAncestorElements(check);
    return visible;
  }

  Finder _where(bool Function(Component) test, String name) =>
      plain.find.byElementPredicate(
        (element) => test(element.component) && _visible(element),
        description: name,
      );

  /// The words that [element] itself puts on the page.
  static List<String> _words(Element element) {
    final component = element.component;
    if (component is Text) return [component.data];
    if (component is TextField && element is StatefulElement) {
      final value = (element.state as TextFieldState).controller.text;
      return [if (value.isEmpty) ?component.decoration.hintText else value];
    }
    if (component is! jaspr.Text) return const [];
    var inside = false;
    element.visitAncestorElements((e) {
      inside = e.component is Text;
      return !inside;
    });
    return inside ? const [] : [component.text];
  }

  Finder _readable(bool Function(String) test, String name) =>
      plain.find.byElementPredicate(
        (element) => _words(element).any(test) && _visible(element),
        description: name,
      );

  Finder text(String text) => _readable((word) => word == text, 'text "$text"');
  Finder textContaining(Pattern text) =>
      _readable((word) => word.contains(text), 'text with "$text"');
  Finder byType(Type type) => _where((c) => c.runtimeType == type, '$type');
  Finder byKey(Key key) => _where((c) => c.key == key, '$key');
  Finder where(bool Function(Component) test) => _where(test, 'a component');
  Finder byTooltip(String text) => _where(
    (c) =>
        c is IconButton && c.tooltip == text ||
        c is Tooltip && c.message == text ||
        c is PopupMenuButton && c.tooltip == text,
    'tooltip "$text"',
  );
  Finder byLabel(Pattern text) => _where(
    (c) => c is Semantics && (c.label?.contains(text) ?? false),
    'label "$text"',
  );
  Finder byIcon(IconData icon) =>
      _where((c) => c is Icon && c.icon == icon, 'an icon');
  Finder field(String name) =>
      _where((c) => c is TextField && c.decoration.name == name, 'field $name');
  Finder withText(Type type, String text) =>
      plain.find.ancestor(of: this.text(text), matching: byType(type));
  Finder descendant({required Finder of, required Finder matching}) =>
      plain.find.descendant(of: of, matching: matching);
  Finder ancestor({required Finder of, required Finder matching}) =>
      plain.find.ancestor(of: of, matching: matching);
}

const see = DashboardFinders();
