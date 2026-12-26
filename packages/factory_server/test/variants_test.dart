import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late Map<String, dynamic> plan;
  late File gradle;
  File write(String path, String content) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  const scheme = 'ios/Runner.xcodeproj/xcshareddata/xcschemes';
  setUp(() {
    root = Directory.systemTemp.createTempSync('variants');
    addTearDown(() => root.deleteSync(recursive: true));
    plan = {};
    for (final role in ['demo', 'production']) {
      plan[role] = {
        'id': 'org.notes.$role',
        'endpoint': 'https://$role.invalid/v1',
        'flavor': role,
        'scheme': role,
        'webBase': '/$role/',
        'product': 'Notes$role',
        'dataDir': 'data_$role',
        'icon': '$role.png',
      };
      write('$role.png', role);
      write('$scheme/$role.xcscheme', '<Scheme/>');
    }
    gradle = write(
      'android/app/build.gradle.kts',
      'productFlavors {create("demo") {} create("production") {}}',
    );
  });
  test('reject swapped Windows identities and API hosts across releases', () {
    for (final field in ['product', 'id', 'dataDir', 'endpoint']) {
      final previous = jsonDecode(jsonEncode(plan));
      final old = previous['production'][field] as String;
      previous['production'][field] = previous['demo'][field];
      previous['demo'][field] = switch (field) {
        'product' || 'dataDir' => old.toUpperCase(),
        'endpoint' => '$old/new',
        _ => old,
      };
      expect(
        () => reviewVariants(root, plan, previous: previous),
        throwsA(isA<Denied>()),
        reason: field,
      );
    }
  });
  test('inventory exposes endpoint change, never URL', () {
    final before = jsonDecode(jsonEncode(plan));
    before['demo']['endpoint'] = 'https://old.invalid';
    final result = reviewVariants(root, plan, previous: before);
    expect(result['demo']['endpointChanged'], isTrue);
    expect(result['production']['endpointChanged'], isFalse);
    expect(jsonEncode(result), isNot(contains('.invalid')));
    expect(result['demo']['webArgs'], ['--base-href', '/demo/']);
    expect(reviewVariants(root, plan)['demo']['endpointChanged'], isNull);
  });
  test(
    'mask comments, nested names, escaped strings and unfinished declarations',
    () {
      expect(
        declaredFlavors(
          'productFlavors { demo { nested {} } /*ignore {}*/ live {} }',
        ),
        {'demo', 'live'},
      );
      expect(
        declaredFlavors(r"""
     val help = "productFlavors { phantom {} }"
     val doc = '''productFlavors { ignored {} }'''
     /* productFlavors { sample {} } */
     productFlavors {
       create("demo") { val url = "https://demo.invalid/}" }
       register('production') { val marker = "/*" }
     }
   """),
        {'demo', 'production'},
      );
      expect(
        declaredFlavors('productFlavors { val label = "demo {}" }'),
        isEmpty,
      );
      expect(
        declaredFlavors('productFlavors { create("demo") { /* unfinished'),
        isEmpty,
      );
    },
  );
  test('conflicts prevent invocation for both roles', () async {
    var calls = 0;
    for (final (key, value) in [
      ('webBase', '/../'),
      ('icon', '../x.png'),
      ('dataDir', 'DATA_PRODUCTION'),
      ('product', 'NOTESPRODUCTION'),
      ('endpoint', 'https://user:password@demo.invalid'),
      ('endpoint', 'https://production.invalid/other'),
      ('token', 'secret'),
      ('dataDir', 'Com1'),
      ('product', 'Notes\n'),
      ('endpoint', 'https://demo.invalid/?'),
    ]) {
      final bad = jsonDecode(jsonEncode(plan));
      bad['demo'][key] = value;
      await expectLater(
        buildVariant(
          root,
          bad,
          'production',
          'windows',
          execute: (cwd, args) async => ++calls,
        ),
        throwsA(isA<Denied>()),
        reason: key,
      );
    }
    expect(calls, 0);
    write('demo.png', 'production');
    expect(
      () => reviewVariants(root, plan),
      throwsA(
        isA<Denied>().having((e) => e.reason, 'reason', 'Identical icons'),
      ),
    );
    gradle.writeAsStringSync('productFlavors { create("production") {} }');
    expect(
      () => reviewVariants(root, plan),
      throwsA(
        isA<Denied>().having((e) => e.reason, 'reason', contains('Flavor')),
      ),
    );
  });
  test(
    'duplicate keys, size, ambiguous scripts and invalid schemes fail closed',
    () {
      expect(
        () => readVariantPlan(write('dup.json', '{"demo":1,"demo":2}')),
        throwsA(anything),
      );
      expect(
        () => readVariantPlan(write('long.json', '{}${" " * 65535}')),
        throwsA(isA<Denied>()),
      );
      for (final markup in [
        '<!DOCTYPE Scheme><Scheme/>',
        '<x/>',
        '<Scheme>',
        '<Scheme xmlns="urn:other"/>',
      ]) {
        write('$scheme/demo.xcscheme', markup);
        expect(
          () => reviewVariants(root, plan),
          throwsA(anything),
          reason: markup,
        );
      }
      write('$scheme/demo.xcscheme', '<Scheme/>');
      write('android/app/build.gradle', gradle.readAsStringSync());
      expect(() => reviewVariants(root, plan), throwsA(isA<Denied>()));
    },
  );
  test('icon cannot follow a link', () {
    final file = File(p.join(root.path, 'demo.png'))..deleteSync();
    Link(file.path).createSync(write('alternate.png', 'different').path);
    expect(() => reviewVariants(root, plan), throwsA(isA<Denied>()));
  }, skip: Platform.isWindows ? 'Link creation may require privileges' : false);
  test('build argv, identities, no signing and sanitized result', () async {
    late List<String> call;
    final demo = await buildVariant(
      root,
      plan,
      'demo',
      'windows',
      execute: (cwd, argv) async {
        expect(cwd.path, root.resolveSymbolicLinksSync());
        call = argv;
        return 0;
      },
    );
    final production = await buildVariant(root, plan, 'production', 'windows');
    expect(production['executed'], isFalse);
    expect(demo['executed'], isTrue);
    expect(demo['directory'], isNot(production['directory']));
    expect(demo['product'], isNot(production['product']));
    expect(jsonEncode(demo), isNot(contains('.invalid')));
    expect(call, contains('--dart-define=DATA_DIR=data_demo'));
    expect(call, contains('--dart-define=VARIANT_ID=org.notes.demo'));
    expect(call, contains('--dart-define=PRODUCT_NAME=Notesdemo'));
    expect(
      production['args'],
      contains('--dart-define=VARIANT_ID=org.notes.production'),
    );
    expect(call.last, '--dart-define=API_BASE=https://demo.invalid/v1');
    for (final (target, extra) in [
      ('web', ['--base-href', '/demo/']),
      ('apk', ['--flavor', 'demo']),
      ('ios', ['--flavor', 'demo', '--no-codesign']),
    ]) {
      final report = await buildVariant(root, plan, 'demo', target);
      expect(report['args'].take(4 + extra.length), [
        'flutter',
        'build',
        target,
        '--debug',
        ...extra,
      ]);
    }
  });
  test('no arbitrary target or role and no success on failed build', () async {
    for (final (role, target) in [
      ('demo', '--release'),
      ('live', 'apk'),
      ('demo', 'ios'),
    ]) {
      await expectLater(
        buildVariant(root, plan, role, target, execute: (cwd, args) async => 1),
        throwsA(isA<Denied>()),
      );
    }
  });
}
