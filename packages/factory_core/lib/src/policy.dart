import 'package:yaml/yaml.dart';

/// Operator policy is data. Unknown fields and unbounded values fail closed.
final class FactoryPolicy {
  final int timeoutMinutes, maxReviewRounds, maxRepairAttempts;
  final num? budgetUsd;

  const FactoryPolicy._(
    this.timeoutMinutes,
    this.maxReviewRounds,
    this.maxRepairAttempts,
    this.budgetUsd,
  );

  factory FactoryPolicy.parse(String source) {
    final values = loadYaml(source);
    if (values is! Map ||
        values.length != 5 ||
        !values.containsKey('budget_usd')) {
      throw const FormatException('Unknown or missing attitude');
    }
    int bound(String field, int maximum) {
      final value = values[field];
      if (value is! int || value < 1 || value > maximum) {
        throw FormatException('$field must be between 1 and $maximum');
      }
      return value;
    }

    bound('version', 1);
    final budget = values['budget_usd'];
    if (budget != null && (budget is! num || !budget.isFinite || budget <= 0)) {
      throw const FormatException('Invalid planning budget');
    }
    return FactoryPolicy._(
      bound('timeout_minutes', 180),
      bound('max_review_rounds', 5),
      bound('max_repair_attempts', 5),
      budget as num?,
    );
  }
}
