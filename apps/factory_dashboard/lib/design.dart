import 'dart:ui' show SemanticsRole;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';

export 'translations.dart';

const ink = Color(0xff14161a);
const muted = Color(0xff555960);
const line = Color(0xffd9dade);
const paper = Color(0xfffafafa);
const mist = Color(0xfff1f2f5);
const panel = Color(0xffffffff);
const gold = Color(0xfff5c451);
const green = Color(0xff186f55);
const red = Color(0xffac3935);
const smallRadius = BorderRadius.all(Radius.circular(8));

// The web app owns these assets. Flutter namespaces the same fonts when
// the dashboard is a dependency of the separate Windows host.
String dashboardFont(String family) =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
    ? 'packages/factory_dashboard/$family'
    : family;

TextStyle geist(
  double size, {
  double weight = 400,
  Color? color,
  double spacing = 0,
  double height = 1.25,
  bool mono = false,
}) => TextStyle(
  fontFamily: dashboardFont(mono ? 'GeistMono' : 'Geist'),
  fontVariations: [FontVariation('wght', weight)],
  color: color,
  fontSize: size,
  height: height,
  letterSpacing: spacing,
);

/// Flutter web exposes SelectableText as a disabled editor with no name.
/// Keep the same native control and expose static, copyable text on the web.
Widget copyableText(String value, {TextStyle? style}) => kIsWeb
    ? Semantics(
        container: true,
        child: SelectionArea(child: Text(value, style: style)),
      )
    : SelectableText(value, style: style);

/// Announce only the translated feedback, never labels or nearby form values.
Widget liveMessage(String value, {TextStyle? style, bool urgent = false}) =>
    Semantics(
      container: true,
      // Use the visible alert itself on the web. Flutter's temporary polite
      // announcer can still belong to an outgoing editor dialog on a 409.
      role: urgent && kIsWeb ? SemanticsRole.alert : SemanticsRole.none,
      liveRegion: !kIsWeb || !urgent,
      child: Text(value, style: style),
    );

Widget label(String value) => Builder(
  builder: (context) => Text(
    value.toUpperCase(),
    style: geist(
      11,
      weight: 500,
      spacing: 1.25,
      color: context.colors.muted,
      mono: true,
    ),
  ),
);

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

const lightColors = (
  ink: ink,
  muted: muted,
  line: line,
  paper: paper,
  mist: mist,
  panel: panel,
  green: green,
  red: red,
);
const darkColors = (
  ink: Color(0xfff3f4f6),
  muted: Color(0xffb2bac5),
  line: Color(0xff414752),
  paper: Color(0xff17191e),
  mist: Color(0xff101216),
  panel: Color(0xff22262e),
  green: Color(0xff72dfb3),
  red: Color(0xffff948d),
);

extension DashboardPalette on BuildContext {
  FactoryColors get colors =>
      Theme.of(this).brightness == Brightness.dark ? darkColors : lightColors;
}

ThemeData factoryTheme({bool dark = false}) {
  final c = dark ? darkColors : lightColors;
  return ThemeData(
    fontFamily: dashboardFont('Geist'),
    brightness: dark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: c.mist,
    colorScheme: dark
        ? const ColorScheme.dark(
            primary: gold,
            onPrimary: ink,
            surface: Color(0xff17191e),
            onSurface: Color(0xfff3f4f6),
            secondaryContainer: gold,
            onSecondaryContainer: ink,
            outline: Color(0xff878e99),
            surfaceContainer: Color(0xff22262e),
            surfaceContainerHighest: Color(0xff303641),
            error: Color(0xffff948d),
          )
        : const ColorScheme.light(
            primary: ink,
            onPrimary: panel,
            surface: paper,
            onSurface: ink,
            secondaryContainer: gold,
            outline: line,
          ),
    dividerColor: c.line,
    chipTheme: ChipThemeData(
      backgroundColor: c.paper,
      labelStyle: geist(
        14,
        weight: 500,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? ink : c.ink,
        ),
      ),
      secondaryLabelStyle: geist(14, color: ink, weight: 600),
      selectedColor: gold,
      side: BorderSide(color: c.line),
      shape: const RoundedRectangleBorder(borderRadius: smallRadius),
      showCheckmark: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: gold,
        foregroundColor: ink,
        shape: const RoundedRectangleBorder(borderRadius: smallRadius),
        minimumSize: const Size(0, 46),
        textStyle: geist(15, weight: 700),
        padding: const EdgeInsets.symmetric(horizontal: 18),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const RoundedRectangleBorder(borderRadius: smallRadius),
        side: const BorderSide(color: Color(0xffc7c9cd)),
        minimumSize: const Size(0, 46),
        textStyle: geist(15, weight: 500),
        padding: const EdgeInsets.symmetric(horizontal: 18),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.paper,
      labelTextStyle: WidgetStatePropertyAll(geist(11, color: c.ink)),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? ink : c.ink,
        ),
      ),
      indicatorColor: gold,
    ),
  );
}

/// Diagram of the three most recent checks, newest on top.
class RunStack extends CustomPainter {
  final List<String> statuses;
  const RunStack(this.statuses);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 420, size.height / 300);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = ink
      ..strokeWidth = 1.7;
    final fill = Paint();
    for (var x = 10; x < 420; x += 16) {
      for (var y = 8; y < 300; y += 16) {
        canvas.drawCircle(
          Offset(x.toDouble(), y.toDouble()),
          .9,
          fill..color = line,
        );
      }
    }
    Path path(List<Offset> points) => Path()..addPolygon(points, true);
    void face(List<Offset> points, Color color) {
      final p = path(points);
      canvas.drawPath(p, fill..color = color);
      canvas.drawPath(p, pen);
    }

    for (final i in [2, 1, 0]) {
      final cy = 89.0 + i * 51;
      final center = Offset(210, cy);
      final a = center + const Offset(-125, 0);
      final b = center + const Offset(0, -62);
      final c = center + const Offset(125, 0);
      final d = center + const Offset(0, 62);
      const side = Offset(0, 17);
      final active = i < statuses.length;
      final color = !active
          ? const Color(0xffa6a9ae)
          : statuses[i] == 'passed'
          ? green
          : red;
      final right = i.isOdd;
      final end = Offset(right ? 386 : 34, cy + 4);
      canvas.drawLine(right ? c : a, end, pen..strokeWidth = 1.2);
      canvas.drawCircle(end, 7, fill..color = paper);
      canvas.drawCircle(end, 7, pen);
      canvas.drawCircle(end, 3.8, fill..color = color);
      pen.strokeWidth = 1.7;
      face([
        a,
        d,
        d + side,
        a + side,
      ], i == 0 ? const Color(0xffe6aa30) : const Color(0xffe3e5e9));
      face([d, c, c + side, d + side], ink);
      face([a, b, c, d], i == 0 ? gold : panel);
      for (int k = 0; k < 4; k++) {
        final pos = d + Offset(18 + k * 8, -.5 * (18 + k * 8) + 9);
        canvas.drawCircle(pos, 1.8, fill..color = panel);
      }
      if (i == 0) {
        final symbol = Paint()
          ..style = PaintingStyle.stroke
          ..color = ink
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.square;
        if (!active) {
          canvas.drawLine(
            center + const Offset(-24, 0),
            center + const Offset(24, 0),
            symbol,
          );
        } else if (statuses.first == 'passed') {
          canvas.drawPath(
            Path()
              ..moveTo(181, 90)
              ..lineTo(203, 101)
              ..lineTo(241, 78),
            symbol,
          );
        } else {
          canvas.drawLine(const Offset(190, 79), const Offset(230, 99), symbol);
          canvas.drawLine(const Offset(190, 99), const Offset(230, 79), symbol);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RunStack oldDelegate) =>
      oldDelegate.statuses.join('|') != statuses.join('|');
}
