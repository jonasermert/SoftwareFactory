import 'dart:convert';
import 'dart:io';
import 'package:factory_core/layers.dart';
import 'package:test/test.dart';

void main() {
  late LayerEditor model;
  late LayerData data;
  setUp(() {
    model = LayerEditor(DateTime.utc(2026, 1, 1));
    data = jsonDecode(model.save());
  });
  test('shortest transitive path, cycle, self loop and unknown dependency', () {
    expect(reviewLayers(data)['blocked'], {
      'app -> db': ['app', 'api', 'db'],
    });
    data['dependencies']['db'] = ['api'];
    expect(reviewLayers(data)['cycles'], [
      ['api', 'db'],
    ]);
    data['dependencies']['app'] = ['app'];
    expect(reviewLayers(data)['cycles'], [
      ['api', 'db'],
      ['app'],
    ]);
    data['dependencies']['api'] = ['unknown'];
    expect(() => reviewLayers(data), throwsFormatException);
  });
  test('exceptions cover one platform through the final allowed day', () {
    final row = {
      'from': 'app',
      'to': 'db',
      'platform': 'web',
      'owner': 'qa',
      'reason': 'migration',
      'until': '2026-01-01',
    };
    data['exceptions'] = [row];
    expect(reviewLayers(data)['blocked'], isEmpty);
    expect(reviewLayers(data)['exempt'], [
      ['app', 'api', 'db'],
    ]);
    data['platform'] = 'ios';
    expect(reviewLayers(data)['new'], ['app -> db']);
    data['platform'] = 'web';
    data['date'] = '2026-01-02';
    expect(reviewLayers(data)['expired'], [
      ['app', 'db'],
    ]);
    row['owner'] = ' ';
    expect(() => reviewLayers(data), throwsFormatException);
  });
  test('baseline and edge delta', () {
    final before = reviewLayers(data);
    data['baseline'] = before['baseline'];
    data['previousEdges'] = before['edges'];
    data['dependencies']['api'] = [];
    final result = reviewLayers(data);
    expect(result['fixed'], ['app -> db']);
    expect(result['removedEdges'], [
      ['api', 'db'],
    ]);
    expect(result['addedEdges'], isEmpty);
  });
  test(
    'round trip, reset, invalid import retention and preservation of metadata',
    () {
      expect(model.permits('UI', 'Daten'), isFalse);
      model.change('UI', 'Daten', true);
      final raw = model.save();
      expect(jsonDecode(raw)['allowed']['UI'], ['Domain', 'Daten']);
      model.reset();
      expect(model.permits('UI', 'Daten'), isFalse);
      model.load(raw);
      expect(model.count, 3);
      for (final invalid in [
        '{}',
        ' ' * 1000001,
        jsonEncode({
          ...data,
          'allowed': {for (var i = 0; i < 61; i++) '$i': []},
        }),
      ]) {
        expect(() => model.load(invalid), throwsA(anything));
        expect(model.save(), raw);
      }
      model.load(
        jsonEncode({
          ...data,
          'custom': {'id': 9},
        }),
      );
      model.change('UI', 'Domain', false);
      expect(jsonDecode(model.save())['custom'], {'id': 9});
    },
  );
  test(
    'Dart command returns 1 for new violations, 0 after baseline and 2 for invalid input',
    () async {
      final folder = Directory.systemTemp.createTempSync('rules-');
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/rules.json');
      for (final expected in [1, 0, 2]) {
        file.writeAsStringSync(expected == 2 ? '{}' : jsonEncode(data));
        final result = await Process.run(Platform.resolvedExecutable, [
          '../../tools/checks/module_rules.dart',
          file.path,
          '--check',
        ]);
        expect(result.exitCode, expected, reason: result.stderr);
        if (expected != 2)
          data['baseline'] = jsonDecode(result.stdout)['baseline'];
      }
    },
    timeout: Timeout(Duration(minutes: 1)),
  );
}
