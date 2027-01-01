part of '../../factory_server.dart';

extension _Laboratory on _OperationsPage {
  Future<List<RowData>> labPanel(int start) async {
    if (op != '') {
      requireRole();
      _allowed(
        ['sample', 'evaluate', 'save'].contains(op) &&
            List.generate(10, (i) => '${start + i}').contains(ref),
      );
    }
    final cards = [
      _card(lab.labGroups[start]!, [
        'Local evaluation · Entries are not externally checked.',
        'Enter only cleaned data. Saved reports are visible in the project.',
      ]),
    ];
    String clip(String input, int n) =>
        String.fromCharCodes(input.runes.take(n));
    for (var n = start; n < start + 10; n++) {
      final key = '$n', tool = lab.labTools[n]!;
      cards.add(
        _card(
          '$n · ${tool.title}',
          [tool.description, 'Example · ${tool.example}'],
          actions: [
            if (operator) ...[
              _choice('Example of how to', 'sample', key),
              _choice('Evaluating your own data', 'evaluate', key, {
                'Enter JSON': tool.example,
              }),
            ],
          ],
        ),
      );
      List rows = await stored('lab', key) ?? [];
      if (op != '' && ref == key) {
        final String raw = op == 'sample' ? tool.example : fields['Enter JSON'];
        final data = {
          ...await lab.evaluateLab(n, raw),
          'project': project,
          'example': op == 'sample',
        };
        final token = _orderHash(data);
        if (op == 'save') {
          _allowed(token == fields['token'], 'Result changed.');
          if (!rows.any((e) => e['token'] == token)) {
            rows = [
              {...data, 'token': token, 'actor': actor['name'], 'at': now},
              ...rows.take(9),
            ];
            await save('lab', key, rows);
          }
        } else {
          cards.add(
            _report(
              op == 'sample' ? 'Example' : 'Preview',
              data,
              [clip(_prettyJSON.convert(data['result']), 5000)],
              actions: [
                if (op == 'evaluate')
                  _choice('Save in the project', 'save', key, {}, {
                    'Enter JSON': raw,
                    'token': token,
                  }),
              ],
            ),
          );
        }
      }
      if (rows.isNotEmpty)
        cards.add(
          _report('Saved results · $key', rows, [
            '${rows.length} Versions',
            clip(_reportLine(rows.first['result']), 700),
          ]),
        );
    }
    return cards;
  }
}
