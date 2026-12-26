import 'dart:convert';
import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  const header = 'phase,issue,state_reason\n';
  final register = readCloseoutRegister(
    '${header}44,1,not_planned\n54,2,completed\n59,3,completed\n',
  );
  Map<String, dynamic> issue(
    int n,
    int phase, {
    String state = 'CLOSED',
    String? reason = 'COMPLETED',
  }) => {
    'number': n,
    'title': 'Phase $phase · Test',
    'state': state,
    'stateReason': reason,
  };
  test('archive covers every registered phase once', () {
    final docs = Directory('../../docs/closeout');
    final rows = readCloseoutRegister(
      File('${docs.path}/issues.csv').readAsStringSync(),
    );
    expect(rows.length, 796);
    final archived = <int, ({int phase, String reason})>{};
    final pattern = RegExp(
      r'^### (\d+) · [^\n]+\n\nIssue (\d+) · `(completed|not_planned)`',
      multiLine: true,
    );
    for (final file in docs.listSync().whereType<File>()) {
      if (!file.path.endsWith('.md')) continue;
      for (final match in pattern.allMatches(
        file.readAsStringSync().replaceAll('\r\n', '\n'),
      )) {
        final id = int.parse(match[2]!);
        expect(archived.containsKey(id), false);
        archived[id] = (phase: int.parse(match[1]!), reason: match[3]!);
      }
    }
    expect(archived, rows);
  });
  test(
    'distinguish missing, extra, reopened, phase and reason differences',
    () {
      final result = reconcileCloseout(register, [
        issue(4, 77, state: 'OPEN', reason: null),
        issue(2, 54, state: 'OPEN'),
        issue(1, 44),
        issue(5, 1001, state: 'OPEN'),
      ]);
      expect(result, {
        'expected': 3,
        'verified': {},
        'missing': [3],
        'mismatch': [
          {'issue': 1, 'problem': 'reason', 'expected': 'not_planned'},
          {'issue': 2, 'problem': 'state'},
        ],
        'extraOpen': [4],
        'release': null,
      });
      expect(reconcileCloseout(register, [issue(2, 45)])['mismatch'], [
        {'issue': 2, 'problem': 'phase'},
      ]);
      expect(
        reconcileCloseout(register, [
          issue(1, 44, reason: 'NOT_PLANNED'),
          issue(2, 54),
          issue(3, 59),
        ])['verified'],
        {'completed': 2, 'not_planned': 1},
      );
      expect(
        () => reconcileCloseout(register, [issue(1, 44), issue(1, 44)]),
        throwsFormatException,
      );
    },
  );
  test(
    'reject malformed columns, duplicate phase, number and unknown reasons',
    () {
      for (final data in [
        '',
        header,
        'phase,issue\n1,1',
        '${header}1,1,completed\n1,2,not_planned',
        '${header}1,1,completed\n2,1,completed',
        '${header}1001,1,completed',
        '${header}1,0,completed',
        '${header}1,1,skipped',
        '${header}1,1,completed,more',
      ]) {
        expect(
          () => readCloseoutRegister(data),
          throwsFormatException,
          reason: data,
        );
      }
      expect(
        readCloseoutRegister('\ufeff${header}"1","2","completed"\r\n')[2],
        (phase: 1, reason: 'completed'),
      );
    },
  );
  test('read BOM-prefixed JSON and enforce export size and key uniqueness', () {
    final temp = Directory.systemTemp.createTempSync('issue-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final csv = File('${temp.path}/r.csv')
      ..writeAsStringSync('${header}44,1,completed\n');
    final export = File('${temp.path}/in.json')
      ..writeAsStringSync('\ufeff${jsonEncode([issue(1, 44)])}');
    expect(verifyCloseout(csv, export)['verified'], {'completed': 1});
    export.writeAsStringSync('[{"number":1,"number":2}]');
    expect(() => verifyCloseout(csv, export), throwsFormatException);
    export.openSync(mode: FileMode.write)
      ..truncateSync(16 * 1024 * 1024 + 1)
      ..closeSync();
    expect(() => verifyCloseout(csv, export), throwsFormatException);
  });
}
