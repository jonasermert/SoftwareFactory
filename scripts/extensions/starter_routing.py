"""Optional Riverpod starter with typed navigation and an injectable repository."""
from pathlib import Path
import yaml
from .common import require


def write(root,files):
    for name,value in files.items():
        path=root/name
        path.parent.mkdir(parents=True,exist_ok=True)
        path.write_text(value,encoding="utf-8")


def dependencies(root,section,values):
    file=root/"pubspec.yaml"
    spec=yaml.safe_load(file.read_text(encoding="utf-8"))
    group=spec.setdefault(section,{})
    for key,value in values.items():
        require(key not in group or group[key]==value,"Divergent dependency · "+key)
        group[key]=value
    file.write_text(yaml.safe_dump(spec,sort_keys=False,allow_unicode=True),encoding="utf-8")


def install(root,plan):
    dependencies(root,"dependencies",{"flutter_riverpod":"^3.0.0","go_router":"^16.0.0"})
    dependencies(root,"dev_dependencies",{"flutter_test":{"sdk":"flutter"}})
    write(root,FILES)
    write(root,{"test/navigation_test.dart":NAVIGATION.replace("APP_PACKAGE",plan["package"])})


FILES={
"lib/main.dart":"""import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() => runApp(const ProviderScope(child: NotesApp()));
""",
"lib/notes/repository.dart":"""abstract interface class NotesRepository {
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
""",
"lib/notes/provider.dart":"""import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'repository.dart';

final notesProvider = Provider<NotesRepository>((ref) => MemoryNotes());
""",
"lib/app.dart":"""import 'package:flutter/material.dart';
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
""",
"lib/notes/page.dart":"""import 'package:flutter/material.dart';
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
""",
"README.md":"""# Notes

Run `flutter pub get`, then `flutter run`. Open the note, edit it and save to return home.
Run `flutter test` to verify navigation. The repository in `lib/notes/provider.dart`
can be replaced with a test double. The basic starter keeps data in memory.
""",
"lefthook.yml":"pre-commit:\n  commands:\n    analyze:\n      run: flutter analyze\n    tests:\n      run: flutter test\n"
}

NAVIGATION="""import 'package:APP_PACKAGE/app.dart';
import 'package:APP_PACKAGE/notes/provider.dart';
import 'package:APP_PACKAGE/notes/repository.dart';
import 'package:flutter/material.dart';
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
"""
