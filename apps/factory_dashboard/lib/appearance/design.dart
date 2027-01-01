import 'package:jaspr/dom.dart' show circle, line, path, polygon, svg;

import '../ui/ui.dart';

export 'translations.dart';

// Fixed colors for surfaces that look the same in both themes.
const ink = Color(0xff14161a);
const panel = Color(0xffffffff);
const gold = Color.theme('gold');
const green = Color(0xff186f55);
const red = Color(0xffac3935);
const smallRadius = BorderRadius.circular(8);

TextStyle geist(
  double size, {
  double weight = 400,
  Color? color,
  double spacing = 0,
  double height = 1.25,
  bool mono = false,
}) => TextStyle(
  color: color,
  fontSize: size,
  weight: weight,
  height: height,
  spacing: spacing,
  mono: mono,
);

/// Announce only the translated feedback, never labels or nearby form values.
Component liveMessage(String value, {TextStyle? style, bool urgent = false}) =>
    Component.element(
      tag: 'div',
      classes: 'region',
      attributes: {'role': urgent ? 'alert' : 'status'},
      children: [Text(value, style: style)],
    );

Component label(String value) => Text(
  value.toUpperCase(),
  style: geist(
    11,
    weight: 500,
    spacing: 1.25,
    color: const Color.theme('muted'),
    mono: true,
  ),
);

/// The colors of the current theme. Both sets are in web/styles.css.
typedef FactoryColors = ({
  Color ink,
  Color muted,
  Color line,
  Color paper,
  Color mist,
  Color panel,
  Color green,
  Color red,
});

const _colors = (
  ink: Color.theme('ink'),
  muted: Color.theme('muted'),
  line: Color.theme('line'),
  paper: Color.theme('paper'),
  mist: Color.theme('mist'),
  panel: Color.theme('panel'),
  green: Color.theme('green'),
  red: Color.theme('red'),
);

extension DashboardPalette on BuildContext {
  FactoryColors get colors => _colors;
}

/// Diagram of the three most recent checks, newest on top.
class RunStack extends StatelessComponent {
  const RunStack(this.statuses, {super.key, required this.label});
  final List<String> statuses;
  final String label;

  static String _points(List<(num, num)> points) =>
      points.map((point) => '${point.$1},${point.$2}').join(' ');

  List<Component> _layer(int i) {
    final cy = 89 + i * 51;
    final a = (85, cy), b = (210, cy - 62), c = (335, cy), d = (210, cy + 62);
    (num, num) below((num, num) point) => (point.$1, point.$2 + 17);
    final active = i < statuses.length;
    final color = !active
        ? const Color(0xffa6a9ae)
        : statuses[i] == 'passed'
        ? green
        : red;
    final right = i.isOdd;
    final end = (right ? 386 : 34, cy + 4);
    Component face(List<(num, num)> points, String fill) =>
        polygon(points: _points(points), attributes: {'fill': fill}, const []);
    return [
      line(
        x1: '${right ? c.$1 : a.$1}',
        y1: '$cy',
        x2: '${end.$1}',
        y2: '${end.$2}',
        const [],
      ),
      circle(
        cx: '${end.$1}',
        cy: '${end.$2}',
        r: '7',
        classes: 'end',
        const [],
      ),
      circle(
        cx: '${end.$1}',
        cy: '${end.$2}',
        r: '3.8',
        classes: 'dot',
        attributes: {'fill': color.css},
        const [],
      ),
      face([a, d, below(d), below(a)], i == 0 ? '#e6aa30' : '#e3e5e9'),
      face([d, c, below(c), below(d)], ink.css),
      face([a, b, c, d], i == 0 ? gold.css : panel.css),
      for (var k = 0; k < 4; k++)
        circle(
          cx: '${228 + k * 8}',
          cy: '${cy + 62 - k * 4}',
          r: '1.8',
          classes: 'light',
          const [],
        ),
      if (i == 0)
        path(
          d: !active
              ? 'M186 $cy L234 $cy'
              : statuses.first == 'passed'
              ? 'M181 90 L203 101 L241 78'
              : 'M190 79 L230 99 M190 99 L230 79',
          classes: 'mark',
          const [],
        ),
    ];
  }

  @override
  Component build(BuildContext context) => svg(
    viewBox: '0 0 420 300',
    classes: 'run-stack',
    attributes: {'role': 'img', 'aria-label': label},
    [
      for (final i in [2, 1, 0]) ..._layer(i),
    ],
  );
}
