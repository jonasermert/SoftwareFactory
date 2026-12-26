import 'package:material_ui/material_ui.dart';

enum Sample { loading, empty, error, success }

class Entry {
  const Entry(this.package, this.name, this.source, this.builders);
  final String package;
  final String name;
  final String source;
  final Map<Sample, WidgetBuilder> builders;
  String get id => '$package/$name';
}

Widget demo(BuildContext context) => LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 480;
        return Flex(
          direction: narrow ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.folder_outlined),
            Text(narrow ? 'Compact' : 'Two-column'),
            IconButton(
              tooltip: 'Opening the folder',
              onPressed: () {},
              icon: const Icon(Icons.open_in_new, size: 16),
            ),
          ],
        );
      },
    );

final entries = [
  for (final package in ['archive', 'search'])
    Entry(package, 'Folder', 'lib/main.dart · demo', {
      Sample.loading: (_) => const LinearProgressIndicator(value: 0.4),
      Sample.empty: (_) => const Text('No entries'),
      if (package == 'archive')
        Sample.error: (_) => const Text(
              'The folder could not be opened. Please try again.',
            ),
      Sample.success: demo,
    }),
];

void main() => runApp(MaterialApp(home: Gallery(entries: entries)));

class Gallery extends StatefulWidget {
  const Gallery({required this.entries, super.key});
  final List<Entry> entries;

  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  int index = 0;
  Sample sample = Sample.success;
  bool rtl = false;
  double scale = 1;
  double width = 320;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entries[index];
    final missing = Sample.values.where((s) => !entry.builders.containsKey(s));
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButton<int>(
              isExpanded: true,
              value: index,
              items: [
                for (final pair in widget.entries.asMap().entries)
                  DropdownMenuItem(value: pair.key, child: Text(pair.value.id)),
              ],
              onChanged: (value) => setState(() => index = value!),
            ),
            Text(entry.source),
            if (missing.isNotEmpty)
              Text(
                  'Missing conditions · ${missing.map((s) => s.name).join(', ')}'),
            Wrap(
              spacing: 8,
              children: [
                for (final state in Sample.values)
                  ChoiceChip(
                    label: Text(state.name),
                    selected: sample == state,
                    onSelected: (_) => setState(() => sample = state),
                  ),
              ],
            ),
            SwitchListTile(
              title: const Text('To the left, to the right'),
              value: rtl,
              onChanged: (value) => setState(() => rtl = value),
            ),
            Text('Text size · ${(scale * 100).round()} %'),
            Slider(
              value: scale,
              min: 1,
              max: 2,
              divisions: 4,
              onChanged: (value) => setState(() => scale = value),
            ),
            Text('Width · ${width.round()}'),
            Slider(
              value: width,
              min: 280,
              max: 1280,
              onChanged: (value) => setState(() => width = value),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final size in [width, 479.0, 480.0, 768.0])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 16),
                      child: SizedBox(
                        width: size,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${size.round()} px'),
                            MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                textScaler: TextScaler.linear(scale),
                                size: Size(
                                    size, MediaQuery.sizeOf(context).height),
                              ),
                              child: Directionality(
                                textDirection:
                                    rtl ? TextDirection.rtl : TextDirection.ltr,
                                child: Builder(
                                  builder: entry.builders[sample] ??
                                      (_) => const Text('No example'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
