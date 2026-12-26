import 'dart:convert';
import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';

final pixel = MemoryImage(base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
));
final startup = Stopwatch();
const slow = bool.fromEnvironment('SLOW_ROW');
const slowIndex = 24;

void main() {
  startup.reset();
  startup.start();
  runApp(const MaterialApp(home: ScrollSample()));
}

class ScrollSample extends StatefulWidget {
  const ScrollSample({super.key});
  @override
  State<ScrollSample> createState() => _ScrollSampleState();
}

class _ScrollSampleState extends State<ScrollSample> {
  int? firstTap;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(
              firstTap == null ? 'Scroll test' : 'First tip · $firstTap ms'),
        ),
        body: ListView.builder(
          itemCount: 400,
          itemExtent: 72,
          itemBuilder: (_, index) {
            if (slow && index == slowIndex) {
              developer.Timeline.timeSync('factory.synthetic.row.24', () {
                final watch = Stopwatch()..start();
                while (watch.elapsedMilliseconds < 24) {
                  // Deliberate profile-only workload in this test fixture.
                }
              });
            }
            return ListTile(
              key: ValueKey(index),
              leading: Image(
                image: ResizeImage(
                  pixel,
                  width: 24 + index % 64,
                  allowUpscaling: true,
                ),
                width: 40,
                height: 40,
              ),
              title: Text('Entry $index'),
              onTap: () => setState(() {
                firstTap ??= startup.elapsedMilliseconds;
                startup.stop();
              }),
            );
          },
        ),
      );
}
