part of '../../factory_server.dart';

List<String> migrationBlockers(
  List<String> sequence,
  RowData after,
  Set<String> checked,
) {
  _allowed(_keys(after, sequence.toSet()) && after.length == sequence.length);
  final edges = <String, Set<String>>{
    for (final key in sequence)
      key: (after[key] as List).cast<String>().toSet(),
  };
  final sorted = <String>{};
  while (sorted.length < sequence.length) {
    final available = sequence
        .where(
          (k) =>
              !sorted.contains(k) &&
              edges[k]!.where(edges.containsKey).every(sorted.contains),
        )
        .toList();
    if (available.isEmpty) return ['Cycle'];
    sorted.addAll(available);
  }
  final seen = <String>{}, errors = <String>[];
  for (final key in sequence) {
    if (!edges[key]!.every(seen.contains))
      errors.add('$key · Previously Missing');
    if (!checked.contains(key)) errors.add('$key · Consumer test missing');
    seen.add(key);
  }
  return errors;
}

extension _PackageMigrations on _OperationsPage {
  Future<List<RowData>> migrationPlan() async {
    final projects = await packageCatalog();
    final targets = {
      for (final e in api.packageLinks(projects))
        if (e['provider'] == project && e['direct']) e['consumer'] as String,
    };
    if (targets.isEmpty) return [_card('No clear consumers', [])];
    final String head = projects[project]!['commit'];
    final List changes = (await get('api', head))?['changes'] ?? [];
    final cards = <RowData>[];
    if (operator)
      cards.add(
        _card(
          'Plan migration',
          targets.sorted(),
          actions: [
            _choice('Check the order', 'preview', '', {
              'Enter JSON':
                  'sequence, after, transition and rollback per consumer',
            }),
          ],
        ),
      );
    if (op.isEmpty) return cards;
    _allowed(['preview', 'confirm'].contains(op));
    final raw = objectField();
    final sequence = (raw['sequence'] as List).cast<String>();
    _allowed(const SetEquality().equals(sequence.toSet(), targets));
    final checked = <String>{};
    for (final key in targets) {
      final digest = _orderHash(_consumerPlan(projects, key, project));
      if ((await get('consumer', digest))?['candidate'] == 'passed')
        checked.add(key);
    }
    final after = raw['after'] as RowData;
    final errors = migrationBlockers(sequence, after, checked);
    _allowed(after.values.every((v) => (v as List).every(targets.contains)));
    final plan = {
      'package': head,
      'sequence': sequence,
      'after': after,
      'symbols': [for (final row in changes) row['symbol']],
      'targets': {
        for (final key in sequence)
          key: {
            'head': projects[key]!['commit'],
            'version': _safeLabel(raw['transition'][key]),
            'rollback': _safeLabel(raw['rollback'][key]),
          },
      },
    };
    if (changes.isEmpty)
      errors.add('API comparison is missing or contains no changes');
    final digest = _orderHash(plan);
    if (op == 'confirm') {
      _allowed(errors.isEmpty && ref == digest);
      for (final key in {project, ...targets}) {
        _allowed(
          app.links().containsKey(key) &&
              await app.checkoutHead(key) == projects[key]!['commit'],
        );
      }
      final ids = [
        for (final key in sequence)
          await _link(
            _orderHash([digest, key]),
            'Migration · $key',
            _literal((plan['targets'] as Map)[key]),
          ),
      ];
      await save('migration', digest, {'plan': plan, 'tasks': ids});
      cards.add(_card('Campaign draft', [ids]));
    }
    cards.add(
      _report(
        'Preview',
        plan,
        [
          sequence.join(' → '),
          ...errors,
          _literal(plan['targets']),
          _literal(plan['symbols']),
        ],
        actions: [
          if (errors.isEmpty && op == 'preview')
            _choice('Create maps and draft', 'confirm', digest, {}, fields),
        ],
      ),
    );
    return cards;
  }
}
