import 'package:material_ui/material_ui.dart';

void main() => runApp(const DraftApp());

class DraftApp extends StatelessWidget {
  const DraftApp({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(
        restorationScopeId: 'sample',
        home: DraftPage(),
      );
}

class DraftPage extends StatefulWidget {
  const DraftPage({super.key});
  @override
  State<DraftPage> createState() => _DraftPageState();
}

class _DraftPageState extends State<DraftPage> with RestorationMixin {
  final draft = RestorableTextEditingController();
  final german = RestorableBool(true);

  @override
  String get restorationId => 'editor';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(draft, 'draft');
    registerForRestoration(german, 'language');
  }

  @override
  void dispose() {
    draft.dispose();
    german.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(german.value ? 'Entwurf' : 'Draft'),
              TextField(controller: draft.value, maxLines: 3),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () =>
                        setState(() => german.value = !german.value),
                    child: Text(german.value ? 'English' : 'German'),
                  ),
                  TextButton(
                    onPressed: draft.value.clear,
                    child: Text(german.value ? 'Verwerfen' : 'Discard'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}
