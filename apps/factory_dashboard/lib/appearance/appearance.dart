import '../ui/ui.dart';
import 'storage.dart'
    if (dart.library.js_interop) 'storage_web.dart'
    as storage;

/// Device preferences stay outside the board, login session and backups.
typedef AppearanceStore = ({
  String? Function() read,
  void Function(String) write,
});

class _Appearance extends InheritedComponent {
  const _Appearance({
    required this.german,
    required this.dark,
    required super.child,
  });
  final bool german, dark;

  static _Appearance? of(BuildContext context) =>
      context.dependOnInheritedComponentOfExactType<_Appearance>();

  @override
  bool updateShouldNotify(_Appearance oldComponent) =>
      oldComponent.german != german || oldComponent.dark != dark;
}

extension AppearanceContext on BuildContext {
  /// `en` or `de`.
  String get language => _Appearance.of(this)?.german ?? false ? 'de' : 'en';
}

class FactoryAppearance extends StatefulComponent {
  const FactoryAppearance({super.key, required this.child, this.store});
  final Component child;
  final AppearanceStore? store;

  @override
  State<FactoryAppearance> createState() => _AppearanceState();
}

class _AppearanceState extends State<FactoryAppearance> {
  late final AppearanceStore store =
      component.store ?? (read: storage.read, write: storage.write);
  bool german = false, dark = false;

  @override
  void initState() {
    super.initState();
    try {
      final saved = store.read();
      if (const {
        'de-light',
        'de-dark',
        'en-light',
        'en-dark',
      }.contains(saved)) {
        german = saved!.startsWith('de-');
        dark = saved.endsWith('-dark');
      }
    } on Object {
      // Storage can be blocked by browser policy or a read-only profile.
    }
    applyPreferences(dark: dark, language: language);
  }

  String get language => german ? 'de' : 'en';
  void change({bool? useGerman, bool? useDark}) {
    setState(() {
      german = useGerman ?? german;
      dark = useDark ?? dark;
    });
    applyPreferences(dark: dark, language: language);
    try {
      store.write('$language-${dark ? 'dark' : 'light'}');
    } on Object {
      // Keep the new settings for this session even if persistence fails.
    }
  }

  @override
  Component build(BuildContext context) =>
      _Appearance(german: german, dark: dark, child: component.child);
}

/// Also available before authentication and on direct public status visits.
class AppearanceControls extends StatelessComponent {
  const AppearanceControls({super.key});

  @override
  Component build(BuildContext context) {
    final owner = context.findAncestorStateOfType<_AppearanceState>();
    final current = _Appearance.of(context);
    if (owner == null || current == null) return const Component.empty();
    final _Appearance(:german, :dark) = current;
    Component choice(String code, String name, bool selected) =>
        Component.element(
          tag: 'button',
          classes: selected ? 'selected' : null,
          attributes: {
            'type': 'button',
            'aria-label': name,
            'aria-pressed': '$selected',
          },
          events: {'click': (_) => owner.change(useGerman: code == 'DE')},
          children: [Component.text(code)],
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const ValueKey('theme-toggle'),
          tooltip: german
              ? (dark ? 'Helles Design' : 'Dunkles Design')
              : (dark ? 'Light theme' : 'Dark theme'),
          onPressed: () => owner.change(useDark: !dark),
          icon: Icon(
            dark ? Icons.lightModeOutlined : Icons.darkModeOutlined,
            size: 20,
          ),
        ),
        Component.element(
          tag: 'div',
          classes: 'languages',
          children: [
            choice('DE', 'Deutsch', german),
            choice('EN', 'English', !german),
          ],
        ),
      ],
    );
  }
}
