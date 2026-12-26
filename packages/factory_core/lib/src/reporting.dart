/// Display a percentage like the stored reference reports. Thresholds must
/// still be evaluated with the original counts.
double reportPercentage(int part, int total) {
  if (total <= 0 || part < 0 || part > total) {
    throw ArgumentError('Expected counts between zero and a positive total');
  }
  return _roundedReport(100.0 * part / total, 2, 100);
}

/// Display a run duration or an average in seconds with millisecond precision.
double reportSeconds(double seconds) => _roundedReport(seconds, 3, 1000);

double _roundedReport(double value, int digits, int scale) {
  // Decimal midpoints exactly representable in binary are odd eighths for
  // two places and odd sixteenths for three. Test the power-of-two factor
  // first so multiplication by the decimal scale cannot introduce a tie.
  if ((value * (1 << (digits + 1))) % 2 == 1) {
    final lower = (value * scale).floor();
    return (lower.isEven ? lower : lower + 1) / scale;
  }
  return double.parse(value.toStringAsFixed(digits));
}
