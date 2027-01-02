import 'appearance.dart';
import '../ui/ui.dart';
import 'german.dart';

/// Only UI copy belongs here. Technical identifiers, user input, logs and
/// other payloads are passed as values and never interpreted as templates.
extension FactoryStrings on BuildContext {
  String tr(String key, [List<Object?> values = const []]) {
    final text = language == 'de' ? germanMessages[key] ?? key : key;
    if (values.isEmpty) return text;
    return text.replaceAllMapped(
      _slot,
      (match) => values[int.parse(match[1]!)].toString(),
    );
  }
}

final _slot = RegExp(r'\{(\d+)\}');
