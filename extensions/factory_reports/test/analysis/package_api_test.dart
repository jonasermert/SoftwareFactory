import 'package:factory_reports/package_api.dart';
import 'package:test/test.dart';

void main() {
  test('package links strip locations and flag conflicting names', () {
    final edges = packageDependencies(
      {
        'dependencies': {
          'lib': {'path': '/private'},
        },
        'dependency_overrides': {
          'other': {'git': 'remote-url'},
        },
      },
      {
        'packages': {
          'dep': {'source': 'other'},
        },
      },
    );
    expect(edges.toString(), isNot(contains('/private')));
    expect(edges.toString(), isNot(contains('remote-url')));
    expect(edges.first['source'], 'unknown');
    expect(edges.last['override'], isTrue);
    final projects = {
      'a': {'name': 'a', 'edges': edges},
      'b': {'name': 'b', 'edges': edges},
      'lib': {'name': 'lib', 'edges': []},
    };
    expect(
      packageLinks(projects).where((e) => e['provider'] == 'lib'),
      hasLength(2),
    );
    expect(
      packageLinks({...projects, 'another': projects['lib']})
          .where((e) => e['conflict']),
      hasLength(2),
    );
  });
  test('API inventory handles named constructors, multiline methods, show and hide', () {
    final lib = {
      'lib/a.dart': "export 'src/b.dart' show Client;",
      'lib/src/b.dart': 'class Client {\n Client.named(\n String key,\n );\n Future<int> read(\n {required int n}\n ) async {\n return 1;\n }\n}\nint other() => 3;',
    };
    final symbols = dartSymbols(lib, 'lib/a.dart', []);
    expect(
      symbols.keys,
      unorderedEquals(['Client', 'Client.Client.named', 'Client.read']),
    );
    expect(symbols['Client.read']?['line'], 5);
    expect(
      dartSymbols(
        {...lib, 'lib/a.dart': "export 'src/b.dart' hide Client;"},
        'lib/a.dart',
        [],
      ).keys,
      ['other'],
    );
    final before = dartSymbols(
      {
        'lib/a.dart': "export 'src/b.dart';",
        'lib/src/b.dart': 'int x(int n) => n;\nint _secret() => 3;',
      },
      'lib/a.dart',
      [],
    );
    expect(before.keys, ['x']);
    expect(compareSymbols(before, {}).single['status'], 'Removed');
    expect(
      compareSymbols(
        before,
        dartSymbols({'lib/a.dart': 'int x(String n) => 0;'}, 'lib/a.dart', []),
      ).single['status'],
      'Check for signature',
    );
  });
  test(
    'API inventory records ambiguous, cyclic, missing and conditional exports',
    () {
      final notes = <String>[];
      final result = dartSymbols(
        {
          'lib/a.dart': "export 'a.dart';\nexport 'missing.dart';\nexport 'package:file.dart';\nexport 'b.dart';\nexport 'c.dart';\nexport 'x.dart' if (dart.library.io) 'y.dart';",
          'lib/b.dart': 'void run() {}',
          'lib/c.dart': 'void run(String key) {}',
        },
        'lib/a.dart',
        notes,
      );
      expect(result.keys, ['run']);
      expect(
        notes,
        containsAll([
          'run · Ambiguous export',
          'lib/a.dart · Cycle or lack of export',
          'lib/missing.dart · Cycle or lack of export',
          'lib/a.dart:6 · Checking export manually',
        ]),
      );
    },
  );
  test('closing named parameters keeps later public functions visible', () {
    Map<String, Map<String, dynamic>> scan(String name) => dartSymbols(
      {
        'lib/main.dart': "export 'src/example.dart';",
        'lib/src/example.dart':
            '''
class Runner {
  const Runner(
    this.label, {
    this.active = false,
  });
  final String label;
  final bool active;
  void run({
    required String input,
  }) {
    void local() {}
  }
}
Map<String, String> $name(Map<String, String> input) {
  return input;
}
''',
      },
      'lib/main.dart',
      [],
    );
    final before = scan('checkoutEnvironment');
    expect(
      before.keys,
      containsAll(['Runner.Runner', 'Runner.run', 'checkoutEnvironment']),
    );
    expect(before.keys, isNot(contains('Runner.local')));
    final changes = compareSymbols(before, scan('isolatedCheckoutEnvironment'));
    expect(changes.map((c) => c['status']), ['Removed', 'Complemented']);
    expect(changes.first['base']['line'], 14);
    expect(changes.last['head']['path'], 'lib/src/example.dart');
  });
}
