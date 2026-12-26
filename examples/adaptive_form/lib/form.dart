import 'package:material_ui/material_ui.dart';

typedef Order = ({String note, int cents});

enum Language {
  en('Order note', 'Content', 'Save',
      'Please enter a message before saving this note.', '12.50 EUR'),
  de(
      'Bestellhinweis',
      'Inhalt',
      'Speichern',
      'Bitte gib vor dem Speichern einen vollständigen Bestellhinweis ein.',
      '12,50 EUR'),
  ar('ملاحظة الطلب', 'المحتوى', 'حفظ', 'يرجى إدخال ملاحظة للطلب قبل الحفظ.',
      '١٢٫٥٠ يورو');

  const Language(this.title, this.label, this.save, this.error, this.total);
  final String title, label, save, error, total;
}

class AdaptiveForm extends StatefulWidget {
  const AdaptiveForm(
      {this.german = false,
      this.language,
      this.onSave,
      this.pseudo = false,
      super.key});
  final bool german;
  final Language? language;
  final ValueChanged<Order>? onSave;
  final bool pseudo;

  @override
  State<AdaptiveForm> createState() => _AdaptiveFormState();
}

class _AdaptiveFormState extends State<AdaptiveForm> {
  final input = TextEditingController();
  final field = FocusNode(debugLabel: 'note');
  final submit = FocusNode(debugLabel: 'save');
  bool error = false;

  @override
  void dispose() {
    input.dispose();
    field.dispose();
    submit.dispose();
    super.dispose();
  }

  String local(String value) =>
      widget.pseudo ? '[!! $value — $value !!]' : value;

  void save() {
    final note = input.text.trim();
    setState(() => error = note.isEmpty);
    if (note.isNotEmpty) widget.onSave?.call((note: note, cents: 1250));
  }

  @override
  Widget build(BuildContext context) {
    final language =
        widget.language ?? (widget.german ? Language.de : Language.en);
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Directionality(
        textDirection:
            language == Language.ar ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          body: SafeArea(
              child: SingleChildScrollView(
            child: AnimatedPadding(
              key: const ValueKey('insets'),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              padding: EdgeInsets.all(compact ? 12 : 32),
              child: FocusTraversalGroup(
                policy: WidgetOrderTraversalPolicy(),
                child: LayoutBuilder(builder: (context, box) {
                  final width =
                      compact ? box.maxWidth : (box.maxWidth - 16) / 2;
                  return Wrap(spacing: 16, runSpacing: 16, children: [
                    SizedBox(
                        width: width,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(local(language.title),
                                  key: const ValueKey('title')),
                              TextField(
                                  controller: input,
                                  focusNode: field,
                                  decoration: InputDecoration(
                                      labelText: language.label),
                                  onSubmitted: (_) => save()),
                              if (error)
                                Semantics(
                                    liveRegion: true,
                                    child: Text(local(language.error),
                                        key: const ValueKey('error'))),
                            ])),
                    SizedBox(
                        width: width,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(language.total,
                                  key: const ValueKey('total')),
                              TextButton(
                                  focusNode: submit,
                                  onPressed: save,
                                  child: Text(local(language.save))),
                            ])),
                  ]);
                }),
              ),
            ),
          )),
        ));
  }
}
