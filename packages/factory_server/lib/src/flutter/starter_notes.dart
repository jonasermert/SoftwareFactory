part of '../../factory_server.dart';

// Generated project sources, never evaluated by the dashboard.
const _notesSources = {
  'routing': {
    'README.md': r'''# Notes

Run `flutter pub get`, then `flutter run`. Open the note, edit it and save to return home.
Run `flutter test` to verify navigation. The repository in `lib/notes/provider.dart`
can be replaced with a test double. The basic starter keeps data in memory.
''',
    'lefthook.yml': r'''pre-commit:
  commands:
    analyze:
      run: flutter analyze
    tests:
      run: flutter test
''',
    'lib/app.dart': r'''import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'notes/page.dart';

enum Destination {
  home('/'),
  note('/note');

  const Destination(this.path);
  final String path;

  void open(BuildContext context) => context.go(path);
}

class NotesApp extends StatefulWidget {
  const NotesApp({super.key});

  @override
  State<NotesApp> createState() => _NotesAppState();
}

class _NotesAppState extends State<NotesApp> {
  late final GoRouter router = GoRouter(routes: [
    GoRoute(
      path: Destination.home.path,
      builder: (context, state) => Scaffold(
        appBar: AppBar(title: const Text('Notes')),
        body: Center(
          child: FilledButton(
            onPressed: () => Destination.note.open(context),
            child: const Text('Open note'),
          ),
        ),
      ),
    ),
    GoRoute(
      path: Destination.note.path,
      builder: (context, state) => NotePage(
        onClose: () => Destination.home.open(context),
      ),
    ),
  ]);

  ThemeData theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xffff862e),
      brightness: brightness,
    ),
    useMaterial3: true,
  );

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    routerConfig: router,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
  );

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }
}
''',
    'lib/main.dart': r'''import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() => runApp(const ProviderScope(child: NotesApp()));
''',
    'lib/notes/page.dart': r'''import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'provider.dart';

class NotePage extends ConsumerStatefulWidget {
  const NotePage({required this.onClose, super.key});
  final VoidCallback onClose;

  @override
  ConsumerState<NotePage> createState() => _NotePageState();
}

class _NotePageState extends ConsumerState<NotePage> {
  final text = TextEditingController();
  bool busy = true;
  bool loaded = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final value = await ref.read(notesProvider).read();
      if (!mounted) return;
      text.text = value;
      loaded = true;
    } catch (_) {
      error = 'Cannot open note';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      await ref.read(notesProvider).save(text.text);
      if (mounted) widget.onClose();
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'Cannot save note';
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: widget.onClose),
      title: const Text('Note'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (error != null) Text(error!),
        if (busy) const LinearProgressIndicator(),
        if (loaded) ...[
          TextField(
            controller: text,
            enabled: !busy,
            decoration: const InputDecoration(labelText: 'Note text'),
          ),
          FilledButton(onPressed: busy ? null : save, child: const Text('Save')),
        ],
      ],
    ),
  );

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }
}
''',
    'lib/notes/provider.dart':
        r'''import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'repository.dart';

final notesProvider = Provider<NotesRepository>((ref) => MemoryNotes());
''',
    'lib/notes/repository.dart': r'''abstract interface class NotesRepository {
  Future<String> read();
  Future<void> save(String text);
}

class MemoryNotes implements NotesRepository {
  MemoryNotes([this.value = '']);

  String value;

  @override
  Future<String> read() async => value;

  @override
  Future<void> save(String text) async {
    value = text;
  }
}
''',
    'test/navigation_test.dart': r'''import 'package:APP_PACKAGE/app.dart';
import 'package:APP_PACKAGE/notes/provider.dart';
import 'package:APP_PACKAGE/notes/repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('opens and saves a note with an override', (tester) async {
    final fake = MemoryNotes('First');
    await tester.pumpWidget(ProviderScope(
      overrides: [notesProvider.overrideWithValue(fake)],
      child: const NotesApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open note'));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Second');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await fake.read(), 'Second');
    expect(find.text('Open note'), findsOneWidget);
  });
}
''',
  },
  'offline': {
    'README.md': r'''
Local storage is enabled. Shared preferences store one non-sensitive example note. Do not use this sample for credentials or critical records.
''',
    'lib/notes/preferences.dart':
        r'''import 'package:shared_preferences/shared_preferences.dart';

import 'repository.dart';

class PreferencesNotes implements NotesRepository {
  static const key = 'factory.notes.v1';

  @override
  Future<String> read() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getString(key) ?? '';
  }

  @override
  Future<void> save(String text) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(key, text)) {
      throw StateError('Note was not saved');
    }
  }
}
''',
    'lib/notes/provider.dart':
        r'''import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preferences.dart';
import 'repository.dart';

final notesProvider = Provider<NotesRepository>((ref) => PreferencesNotes());
''',
    'test/storage_test.dart':
        r'''import 'package:APP_PACKAGE/notes/preferences.dart';
import 'package:APP_PACKAGE/notes/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a second repository can reload a note', () async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesNotes().save('First');
    expect(await PreferencesNotes().read(), 'First');
    final memory = MemoryNotes();
    expect(await memory.read(), isEmpty);
  });
}
''',
  },
  'tests': {
    'README.md': r'''
Run `flutter test integration_test/start_test.dart -d DEVICE` on a test device. Use `flutter test --dart-define=SIMULATE_LOSS=true test/repository_test.dart` for a deliberate failing example. Remove the flag for the normal run.
''',
    'integration_test/start_test.dart':
        r'''import 'package:APP_PACKAGE/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('launch and open the editor', (tester) async {
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('Open note'), findsOneWidget);
    await tester.tap(find.text('Open note'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
  });
}
''',
    'test/repository_test.dart':
        r'''import 'package:APP_PACKAGE/notes/repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _LosesUpdates extends MemoryNotes {
  @override
  Future<void> save(String text) async {}
}

void main() {
  test('a second save replaces the first note', () async {
    const simulateLoss = bool.fromEnvironment('SIMULATE_LOSS');
    final NotesRepository notes = simulateLoss ? _LosesUpdates() : MemoryNotes();
    await notes.save('First');
    await notes.save('Second');
    expect(await notes.read(), 'Second');
  });
}
''',
  },
};
