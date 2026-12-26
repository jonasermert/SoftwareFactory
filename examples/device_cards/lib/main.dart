import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _product = String.fromEnvironment('PRODUCT_NAME', defaultValue: 'Cards');
const _endpoint = String.fromEnvironment(
  'API_BASE',
  defaultValue: 'https://demo.invalid/v1',
);

/// Lets a test run open the dialog at its own folder.
const _startFolder = String.fromEnvironment('START_FOLDER');

Future<String?> _pickFolder() => getDirectoryPath(
      initialDirectory: _startFolder.isEmpty ? null : _startFolder,
    );

/// Written on the first start only. No real account appears in this sample.
const syntheticCards = ['Konto Ada', 'Konto Ben'];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SharedPreferences.getInstance();
  if (!store.containsKey('cards'))
    await store.setStringList('cards', syntheticCards);
  runApp(CardsApp(store: store));
}

/// Returns the folder's entries, or a message the user can act on.
Future<(List<String>, String?)> readFolder(String path) async {
  try {
    final names = [
      await for (final entry in Directory(path).list(followLinks: false))
        entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty),
    ]..sort();
    return (names, null);
  } on PathNotFoundException {
    return (
      <String>[],
      'Der Ordner wurde nicht gefunden. Wähle ihn erneut aus.',
    );
  } on FileSystemException {
    return (
      <String>[],
      'Kein Zugriff auf diesen Ordner. Wähle ihn über „Ordner öffnen“ aus.',
    );
  }
}

class CardsApp extends StatelessWidget {
  const CardsApp({
    super.key,
    required this.store,
    this.pickFolder = _pickFolder,
  });
  final SharedPreferences store;
  final Future<String?> Function() pickFolder;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: _product,
        restorationScopeId: 'cards',
        home: CardsPage(store: store, pickFolder: pickFolder),
      );
}

class CardsPage extends StatefulWidget {
  const CardsPage({super.key, required this.store, required this.pickFolder});
  final SharedPreferences store;
  final Future<String?> Function() pickFolder;

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> with RestorationMixin {
  final draft = RestorableTextEditingController();
  List<String> entries = [];
  String? notice;

  @override
  String get restorationId => 'editor';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) =>
      registerForRestoration(draft, 'draft');

  @override
  void initState() {
    super.initState();
    final last = widget.store.getString('folder');
    if (last != null) _read(last);
  }

  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  Future<void> _read(String path) async {
    final (names, problem) = await readFolder(path);
    if (!mounted) return;
    setState(() {
      entries = names;
      notice = problem ?? 'Ordner gelesen. Einträge: ${names.length}';
    });
  }

  Future<void> _open() async {
    final path = await widget.pickFolder();
    // Cancelling keeps the previous folder and its entries.
    if (path == null) return;
    await widget.store.setString('folder', path);
    await _read(path);
  }

  Future<void> _save() async {
    final text = draft.value.text.trim();
    if (text.isEmpty) return;
    final cards = widget.store.getStringList('cards') ?? [];
    await widget.store.setStringList('cards', [...cards, text]);
    if (!mounted) return;
    setState(draft.value.clear);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(_product)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Server: ${Uri.parse(_endpoint).host}'),
              TextField(
                controller: draft.value,
                decoration: const InputDecoration(labelText: 'Entwurf'),
              ),
              Wrap(
                children: [
                  TextButton(onPressed: _save, child: const Text('Speichern')),
                  TextButton(
                      onPressed: _open, child: const Text('Ordner öffnen')),
                ],
              ),
              if (notice != null)
                Semantics(liveRegion: true, child: Text(notice!)),
              for (final name in entries) Text('Datei: $name'),
              for (final card
                  in widget.store.getStringList('cards') ?? <String>[])
                ListTile(title: Text(card)),
            ],
          ),
        ),
      );
}
