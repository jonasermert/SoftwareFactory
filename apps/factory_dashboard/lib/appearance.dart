import 'package:material_ui/material_ui.dart';

import 'appearance_store.dart'
    if (dart.library.js_interop) 'appearance_web.dart'
    as storage;
import 'design.dart';

/// Device preferences stay outside the board, login session and backups.
typedef AppearanceStore = ({
  String? Function() read,
  void Function(String) write,
});

class FactoryAppearance extends StatefulWidget {
  const FactoryAppearance({super.key, required this.builder, this.store});
  final Widget Function(Locale locale, ThemeData theme) builder;
  final AppearanceStore? store;

  @override
  State<FactoryAppearance> createState() => _AppearanceState();
}

class _AppearanceState extends State<FactoryAppearance> {
  late final AppearanceStore store =
      widget.store ?? (read: storage.read, write: storage.write);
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
  }

  String get language => german ? 'de' : 'en';
  void change({bool? useGerman, bool? useDark}) {
    setState(() {
      german = useGerman ?? german;
      dark = useDark ?? dark;
    });
    try {
      store.write('$language-${dark ? 'dark' : 'light'}');
    } on Object {
      // Keep the new settings for this session even if persistence fails.
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(Locale(language), factoryTheme(dark: dark));
}

/// Also available before authentication and on direct public status visits.
class AppearanceControls extends StatelessWidget {
  const AppearanceControls({super.key});

  @override
  Widget build(BuildContext context) {
    final owner = context.findAncestorStateOfType<_AppearanceState>();
    if (owner == null) return const SizedBox.shrink();
    final german = Localizations.localeOf(context).languageCode == 'de';
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        IconButton(
          key: const ValueKey('theme-toggle'),
          tooltip: german
              ? (dark ? 'Helles Design' : 'Dunkles Design')
              : (dark ? 'Light theme' : 'Dark theme'),
          onPressed: () => owner.change(useDark: !dark),
          icon: Icon(
            dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            size: 20,
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: smallRadius,
            border: Border.all(color: context.colors.line),
            color: context.colors.panel,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final code in ['DE', 'EN'])
                Semantics(
                  selected: (code == 'DE') == german,
                  child: TextButton(
                    key: ValueKey('language-$code'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: const RoundedRectangleBorder(
                        borderRadius: smallRadius,
                      ),
                      foregroundColor: (code == 'DE') == german
                          ? ink
                          : context.colors.ink,
                      backgroundColor: (code == 'DE') == german ? gold : null,
                    ),
                    onPressed: () => owner.change(useGerman: code == 'DE'),
                    child: Text(
                      code,
                      semanticsLabel: code == 'DE' ? 'Deutsch' : 'English',
                      style: TextStyle(
                        fontFamily: dashboardFont('GeistMono'),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
