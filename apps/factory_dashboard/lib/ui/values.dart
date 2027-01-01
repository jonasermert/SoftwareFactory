import 'package:jaspr/dom.dart' show Styles;

/// Small immutable values that turn into CSS. Sizes are written in rem so the
/// dashboard follows the font size set in the browser.
String rem(num px) {
  if (px == 0) return '0';
  final value = (px / 16).toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '');
  return '${value.endsWith('.') ? value.substring(0, value.length - 1) : value}rem';
}

/// A width can be infinite, which means the full width of the parent.
String _extent(double value) => value.isInfinite ? '100%' : rem(value);

Styles? inline(Map<String, String> values) =>
    values.isEmpty ? null : Styles(raw: values);

/// A fixed RGB value or a name from web/styles.css that follows the theme.
class Color {
  const Color(this._value) : _name = null;
  const Color.theme(String this._name) : _value = 0;
  final int _value;
  final String? _name;

  /// The same color, mostly transparent, as a background.
  Color get faint => _Mixed(css);

  String get css => _name != null
      ? 'var(--$_name)'
      : '#${(_value & 0xffffff).toRadixString(16).padLeft(6, '0')}';

  @override
  bool operator ==(Object other) =>
      other is Color && other._value == _value && other._name == _name;
  @override
  int get hashCode => Object.hash(_value, _name);
}

class _Mixed extends Color {
  const _Mixed(this._base) : super(0);
  final String _base;
  @override
  String get css => 'color-mix(in srgb, $_base 16%, transparent)';
}

class EdgeInsets {
  const EdgeInsets.fromLTRB(this.left, this.top, this.right, this.bottom);
  const EdgeInsets.all(double value)
    : this.fromLTRB(value, value, value, value);
  const EdgeInsets.only({
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
  });
  const EdgeInsets.symmetric({double horizontal = 0, double vertical = 0})
    : this.fromLTRB(horizontal, vertical, horizontal, vertical);
  static const zero = EdgeInsets.all(0);
  final double left, top, right, bottom;

  String get css => '${rem(top)} ${rem(right)} ${rem(bottom)} ${rem(left)}';
}

class BorderRadius {
  const BorderRadius.circular(this.radius);
  final double radius;
}

class BorderSide {
  const BorderSide({required this.color, this.width = 1});
  final Color color;
  final double width;
  String get css => '${width}px solid ${color.css}';
}

class Border {
  const Border({this.top, this.right, this.bottom, this.left});
  const Border.symmetric({BorderSide? horizontal, BorderSide? vertical})
    : top = horizontal,
      bottom = horizontal,
      left = vertical,
      right = vertical;
  Border.all({required Color color, double width = 1})
    : this.symmetric(
        horizontal: BorderSide(color: color, width: width),
        vertical: BorderSide(color: color, width: width),
      );
  final BorderSide? top, right, bottom, left;

  Map<String, String> get css => {
    'border-top': ?top?.css,
    'border-right': ?right?.css,
    'border-bottom': ?bottom?.css,
    'border-left': ?left?.css,
  };
}

class BoxDecoration {
  const BoxDecoration({this.color, this.border, this.borderRadius});
  final Color? color;
  final Border? border;
  final BorderRadius? borderRadius;

  Map<String, String> get css => {
    if (color != null) 'background-color': color!.css,
    ...?border?.css,
    if (borderRadius != null) 'border-radius': rem(borderRadius!.radius),
  };
}

class BoxConstraints {
  const BoxConstraints({this.maxWidth, this.maxHeight, this.minHeight});
  final double? maxWidth, maxHeight, minHeight;

  Map<String, String> get css => {
    if (maxWidth != null) 'max-width': _extent(maxWidth!),
    if (maxHeight != null) 'max-height': _extent(maxHeight!),
    if (minHeight != null) 'min-height': _extent(minHeight!),
  };
}

Map<String, String> sizeCss(double? width, double? height) => {
  if (width != null) 'width': _extent(width),
  if (height != null) 'height': _extent(height),
};

enum Alignment {
  centerLeft('flex-start', 'center'),
  center('center', 'center'),
  centerRight('flex-end', 'center'),
  topCenter('center', 'flex-start');

  const Alignment(this.horizontal, this.vertical);
  final String horizontal, vertical;
}

class TextStyle {
  const TextStyle({
    this.color,
    this.fontSize,
    this.weight,
    this.height,
    this.spacing = 0,
    this.mono = false,
  });
  final Color? color;
  final double? fontSize, weight, height;
  final double spacing;
  final bool mono;

  Map<String, String> get css => {
    if (color != null) 'color': color!.css,
    if (fontSize != null) 'font-size': rem(fontSize!),
    if (weight != null) 'font-weight': '${weight!.round()}',
    if (height != null) 'line-height': '$height',
    if (spacing != 0) 'letter-spacing': rem(spacing),
    if (mono) 'font-family': 'var(--mono)',
  };
}

enum TextOverflow { ellipsis }

enum TextAlign { left, center, right }
