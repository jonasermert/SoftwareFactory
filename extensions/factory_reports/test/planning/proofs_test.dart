import 'package:factory_core/factory_core.dart';
import 'package:factory_reports/factory_reports.dart';
import 'package:test/test.dart';

void main() {
  test('phase priorities cover 208 to 500 independently of input order', () {
    final statuses = {for (var n = 208; n <= 500; n++) n: 'open'};
    final gaps = phasePriorities(statuses);
    expect(gaps, hasLength(293));
    expect(gaps.map((gap) => gap['phase']), unorderedEquals(statuses.keys));
    expect(gaps.first['phase'], 208);
    expect(
      phasePriorities(Map.fromEntries(statuses.entries.toList().reversed)),
      gaps,
    );
    expect(
      phasePriorities(statuses.map((n, _) => MapEntry(n, 'verified'))),
      isEmpty,
    );
  });

  test(
    'returned proof precedes risk, checkout drift, expiry and pending work',
    () {
      final gaps = phasePriorities({
        for (var n = 208; n <= 500; n++) n: 'verified',
        211: 'open',
        214: 'Review pending',
        212: 'expired',
        213: 'different commit',
        271: 'open',
        311: 'Changes requested',
      });
      expect(gaps.map((gap) => (gap['phase'], gap['priority'])), [
        (311, 1),
        (271, 1),
        (213, 2),
        (212, 2),
        (211, 3),
        (214, 3),
      ]);
    },
  );

  test('preserve the Python acceptance contracts and phase priority order at 43bbea6', () {
    expect(
      orderHash(acceptancePacks),
      'e2d348e333f975d3b55ed2fa068f01d82b9f0474e4159f06d4a5e94c15dc9b30',
    );
    expect(
      orderHash(labIssues),
      '423075ca851f0c20648575088bd341a817fc025c510eb842b23e62749e46517b',
    );
    expect(
      orderHash(reviewGroups),
      'f14651b88c60a45993d8a5d73adec79bc34d9e5332803623284b8a5e5e758216',
    );
    final empty = phaseOverview('softwarefactory', 'a' * 40, 10, {});
    expect(empty['entries'], hasLength(819));
    expect(
      orderHash(empty),
      '62de2d5288b400177c843f85a7be834d7d3738a9297811f822f1d3cc90586347',
    );
    final statuses = {for (int i = 208; i <= 500; i++) i: 'open'};
    expect(
      orderHash(phasePriorities(statuses)),
      'a98b119caf495cd49bd0853265fda449aeb493bc337f66eccc0d312016cb9d33',
    );
    statuses[250] = 'Changes requested';
    expect(phasePriorities(statuses).first['phase'], 250);
  });
  test(
    'evidence requires an independent current review of the original criteria',
    () {
      final item = (acceptancePacks['proof_hosts']!['cases'] as List).first;
      final row = {
        'commit': 'a',
        'issue': item['issue'],
        'contract': orderHash(item),
        'author': 'Owner',
        'time': 2,
        'review': {'accepted': true, 'time': 4, 'actor': 'other'},
      };
      expect(acceptanceStatus(row, item, 'a', 5), 'verified');
      expect(acceptanceStatus(row, item, 'b', 5), 'different commit');
      expect(acceptanceStatus(row, item, 'a', 3), 'Review review');
      expect(acceptanceStatus(row, item, 'a', 1), 'Check time');
      expect(
        acceptanceStatus({...row, 'contract': 'stale'}, item, 'a', 5),
        'Criteria modified',
      );
      expect(
        acceptanceStatus({...row, 'author': ' OTHER '}, item, 'a', 5),
        'Review review',
      );
      expect(
        labStatus({...row, 'submitted': 2}, 'a', 2 + phaseAge),
        'verified',
      );
      expect(labStatus({...row, 'submitted': 2}, 'a', 3 + phaseAge), 'expired');
      expect(labStatus({...row, 'submitted': 2}, 'a', 1), 'expired');
    },
  );
}
