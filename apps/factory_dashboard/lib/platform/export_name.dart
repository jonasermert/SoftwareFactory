/// Keep the web download and native save dialog on the same allowlist.
/// Only validated numeric order coordinates may contribute to a filename.
String? exportName(String format) => switch (format) {
  'csv' => 'factory-analytics.csv',
  'json' => 'factory-analytics.json',
  'knowledge' => 'factory-context.json',
  'setup' => 'factory-setup.json',
  'md' => 'factory-review.md',
  'report' => 'factory-report.json',
  'bench-json' => 'factory-bench.json',
  'bench-csv' => 'factory-bench.csv',
  'report-md' => 'factory-report.md',
  _ =>
    RegExp(r'^order-[1-9][0-9]*-v[1-9][0-9]*$').hasMatch(format)
        ? 'factory-$format.json'
        : null,
};
