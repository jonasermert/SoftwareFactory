import '../appearance/appearance.dart';

import 'package:material_ui/material_ui.dart';

import 'desktop_runtime.dart';
import '../appearance/design.dart';
import '../dashboard.dart' show FactoryApp, taskEntry;
import '../setup/storage_panel.dart';

Uri? desktopTaskEntry(List<String> args) {
  if (args.length != 2 || args.first != '--task') return null;
  final uri = Uri.tryParse(args.last);
  if (uri == null || uri.path != args.last || taskEntry(uri) == null) {
    return null;
  }
  return uri;
}

class DesktopHost extends StatelessWidget {
  const DesktopHost({
    super.key,
    required this.runtime,
    required this.files,
    this.initialUri,
  });
  final DesktopRuntime runtime;
  final DesktopFiles files;
  final Uri? initialUri;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: runtime,
    builder: (_, child) {
      final engine = runtime.engine;
      if (engine != null) {
        return FactoryApp(
          key: ValueKey(runtime.revision),
          // A task numbered the same in another profile is a different entry.
          initialUri: runtime.revision == 1 ? initialUri : null,
          transport: engine.request,
          desktopSetup: true,
          files: files,
          restarts: runtime.restarts,
        );
      }
      return FactoryAppearance(
        builder: (locale, theme) => MaterialApp(
          locale: locale,
          supportedLocales: const [Locale("en"), Locale("de")],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppearanceControls(),
                      const Icon(Icons.layers_outlined, size: 44, color: gold),
                      const SizedBox(height: 18),
                      Text(
                        runtime.failed
                            ? context.tr("Local engine not reachable")
                            : runtime.restarts > 0
                            ? context.tr("Connection is restored …")
                            : context.tr("Starting Software Factory …"),
                        style: geist(24, weight: 700),
                      ),
                      const SizedBox(height: 14),
                      if (runtime.failed) ...[
                        Text(
                          context.tr(
                            "Please check engine files and data folders.",
                          ),
                        ),
                        SelectableText(runtime.folder),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: runtime.start,
                          child: Text(context.tr("Retry")),
                        ),
                      ] else
                        const CircularProgressIndicator(),
                      if (runtime.restarts > 0)
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            context.tr(
                              "Please re-register and review the last changes.",
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
