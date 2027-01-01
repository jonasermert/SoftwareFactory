import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:factory_reports/lab.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('compare the source scanner against resolved Dart imports and diagnostics', () async {
    final folder = await Directory.systemTemp.createTemp('library-map-');
    addTearDown(() => folder.delete(recursive: true));
    final root = folder.resolveSymbolicLinksSync();
    const files = <String, String>{
      'model.dart': 'class Order { const Order(); }',
      'app.dart': """// import 'comment.dart';
import
    'model.dart'
    as orders
    show Order;

const orders.Order
    first = orders.Order();
""",
      'invalid.dart': "import 'model.dart'",
    };
    for (final entry in files.entries) {
      File(p.join(root, entry.key)).writeAsStringSync(entry.value);
    }
    final contexts = AnalysisContextCollection(includedPaths: [root]);
    addTearDown(contexts.dispose);
    final failed = <String>[], analyzer = <List<String>>[];
    for (final name in files.keys) {
      final file = p.join(root, name);
      final result =
          await contexts.contextFor(file).currentSession.getResolvedUnit(file)
              as ResolvedUnitResult;
      if (result.diagnostics.isNotEmpty) {
        failed.add(name);
        continue;
      }
      for (final directive
          in result.unit.directives.whereType<ImportDirective>()) {
        final target = directive.libraryImport!.importedLibrary!;
        final actual = p.basename(target.firstFragment.source.fullName);
        analyzer.add([name, actual]);
        expect(result.lineInfo.getLocation(directive.offset).lineNumber, 2);
        expect(target.getClass('Order'), isNotNull);
      }
    }
    expect(failed, ['invalid.dart']);
    expect(analyzer, [
      ['app.dart', 'model.dart'],
    ]);
    final report = libraryMap({'files': files, 'analyzer': analyzer});
    expect(report['failed'], failed);
    expect(report['edges'].single['line'], 2);
    expect(report['edges'].single['alias'], 'orders');
    expect(report['analyzerOnly'], isEmpty);
    expect(report['staticOnly'], isEmpty);
    // Compare with a divergent snapshot to exercise both difference directions.
    final changed = libraryMap({
      'files': files,
      'analyzer': [
        ['app.dart', 'removed.dart'],
      ],
    });
    expect(changed['staticOnly'], analyzer);
    expect(changed['analyzerOnly'], [
      ['app.dart', 'removed.dart'],
    ]);
  });
}
