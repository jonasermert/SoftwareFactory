/// Input-only, local operations evaluations. The CLI and both dashboards
/// share the same validator and never execute submitted source.
library;

import 'dart:async';
import 'dart:collection';

import 'package:cryptography/cryptography.dart' as signing;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:archive/archive.dart' as archive;
import 'package:timezone/data/latest_all.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import 'package:collection/collection.dart';
import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';
part 'src/labs/lab_data.dart';
part 'src/labs/lab_architecture.dart';
part 'src/labs/lab_navigation.dart';
part 'src/analysis/library_map.dart';
part 'src/labs/lab_design.dart';
part 'src/labs/lab_scan.dart';
part 'src/labs/lab_incident.dart';
part 'src/labs/lab_portfolio.dart';
part 'src/labs/lab_restoration.dart';
part 'src/labs/lab_reference.dart';
part 'src/labs/lab_collaboration.dart';
part 'src/labs/lab_rollout.dart';
part 'src/labs/lab_stores.dart';
part 'src/labs/lab_product.dart';
part 'src/labs/lab_agents.dart';
part 'src/labs/lab_isolation.dart';
part 'src/labs/lab_channels.dart';
part 'src/labs/lab_workspace.dart';
part 'src/labs/lab_documentation.dart';
part 'src/labs/lab_supply.dart';
part 'src/labs/lab_android.dart';
part 'src/labs/lab_apple.dart';
part 'src/labs/lab_desktop.dart';
part 'src/labs/lab_strategy.dart';
part 'src/labs/lab_visual.dart';
part 'src/labs/lab_performance.dart';
part 'src/labs/lab_fixtures.dart';
part 'src/labs/lab_database.dart';
part 'src/labs/lab_offline.dart';
part 'src/reviews/operations_review.dart';
part 'src/reviews/test_review.dart';
part 'src/labs/lab_api.dart';
part 'src/reviews/api_review.dart';
part 'src/labs/lab_accessibility.dart';
part 'src/labs/lab_locale.dart';
part 'src/reviews/arb_review.dart';
part 'src/reviews/journey_review.dart';
part 'src/reviews/flutter_review.dart';
part 'src/reviews/arb_direction.dart';

/// Offline JSON report commands exposed by the operator.
const reviewCommands = <String, Object Function(Map<String, dynamic>)>{
  'journey-criteria': journeyCriteria,
  'journey-parity': journeyParity,
  'component-status': componentStatus,
  'error-groups': errorGroups,
  'github-review-state': githubReviewState,
  'integration-waves': integrationWaves,
  'worker-scope': workerScope,
  'device-reservations': deviceReservations,
  'flutter-selection': flutterSelection,
  'golden-regions': goldenRegions,
  'layout-session': layoutSession,
  'library-map': libraryMap,
  'staged-distribution': stagedDistribution,
  'suite-stability': suiteStability,
  'route-replay': replayRoutes,
  'api-compatibility': apiCompatibility,
  'theme-tokens': themeTokens,
  'frame-budgets': frameBudgets,
  'semantics-review': reviewSemantics,
};

typedef _Map = Map<String, dynamic>;
const _equal = DeepCollectionEquality();

class LabTool {
  const LabTool(this.issue, this.title, this.description, this.example);
  final int issue;
  final String title, description, example;
}

void _check(bool ok, [String reason = 'Check data format or values.']) {
  if (!ok) throw FormatException(reason);
}

void _bounded(dynamic value, int depth) {
  _check(depth <= 16, 'Too many nestings.');
  if (value is int)
    _check(value >= -1000000000000000 && value <= 1000000000000000);
  if (value is List || value is Map) {
    final Iterable items = value is Map ? value.values : value;
    _check(items.length <= 512, 'Maximal 512 Elements per collection.');
    for (final child in items) {
      _bounded(child, depth + 1);
    }
  }
}

// Include the default JSON spaces after commas and colons in the byte budget.
int _spaces(dynamic v) {
  final Iterable items;
  if (v is Map) {
    items = v.values;
  } else if (v is List) {
    items = v;
  } else {
    return 0;
  }
  return (v is Map ? items.length : 0) +
      max<int>(0, items.length - 1) +
      items.fold<int>(0, (n, x) => n + _spaces(x));
}

FutureOr<_Map> evaluateLab(int phase, String raw) {
  final tool = labTools[phase];
  _check(tool != null, 'Phase not installed.');
  _check(utf8.encode(raw).length <= 48000);
  try {
    final args = decodeUniqueJson(raw, maxDepth: 17);
    _bounded(args, 0);
    final fields = (jsonDecode(tool!.example) as _Map).keys;
    _check(
      args is _Map &&
          args.length == fields.length &&
          fields.every(args.containsKey),
      'Compare input fields with the example.',
    );
    final hash = orderHash(args);
    final output = switch ((phase - 221) ~/ 10) {
      0 => _architecture(phase, args),
      1 => _navigation(phase, args),
      2 => _design(phase, args),
      3 => _accessibility(phase, args),
      4 => _locale(phase, args),
      5 => _database(phase, args),
      6 => _offline(phase, args),
      7 => _api(phase, args),
      8 => _strategy(phase, args),
      9 => _visual(phase, args),
      10 => _performance(phase, args),
      11 => _androidLab(phase, args),
      12 => _apple(phase, args),
      13 => _desktop(phase, args),
      14 => _channels(phase, args),
      15 => _workspace(phase, args),
      16 => _documentation(phase, args),
      17 => _supply(phase, args),
      18 => _product(phase, args),
      19 => _agents(phase, args),
      20 => _isolation(phase, args),
      21 => _collaboration(phase, args),
      22 => _rollout(phase, args),
      23 => _stores(phase, args),
      24 => _incident(phase, args),
      25 => _portfolio(phase, args),
      26 => _restoration(phase, args),
      27 => _reference(phase, args),
      _ => throw const FormatException('Phase not installed.'),
    };
    _Map encodeResult(dynamic output) {
      final encoded = orderJson(output);
      _check(
        utf8.encode(encoded).length + _spaces(output) <= 120000,
        'Result too big. Reduce the choice.',
      );
      return {
        'phase': phase,
        'issue': tool.issue,
        'title': tool.title,
        'inputHash': hash,
        'result': jsonDecode(encoded),
      };
    }

    if (output is Future) return output.then<_Map>(encodeResult);
    return encodeResult(output);
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Check data format or values.');
  }
}

List<String> _lines(String s) => const LineSplitter().convert(s);
List<String> _strings(dynamic v) => (v as List).cast<String>();
List _ordered(Iterable v) => v.toSet().toList()..sort();
Iterable<MapEntry<String, dynamic>> _entries(dynamic v) =>
    (v as Map).cast<String, dynamic>().entries;
List _diff(List a, List b) => _ordered(a.toSet().difference(b.toSet()));
List _intersection(List a, List b) =>
    _ordered(a.toSet().intersection(b.toSet()));
