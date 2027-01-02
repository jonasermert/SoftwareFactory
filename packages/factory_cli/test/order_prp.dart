import 'dart:convert';
import 'dart:io';
import 'package:factory_core/factory_core.dart';

void reject(void Function() run) {
  try {
    run();
  } on FormatException {
    return;
  }
  throw StateError('Expected invalid PRP to be refused.');
}

void main() {
  final order =
      jsonDecode(
            File('docs/contracts/orders.json').readAsStringSync(),
          )[0]['doc']
          as Map<String, dynamic>;
  final draft = draftContext(order);
  reject(() => orderPrp(order, draft));
  draft['example'] = 'Follow the existing board tile.';
  draft['documentation'] = 'Use the viewer role in the board guide.';
  final first = draft['slices'].first;
  first['red'] = 'Missing reason fails the widget test.';
  first['green'] = 'Display the blocking issue number.';
  first['refactor'] = 'Reuse the link widget and rerun the suite.';
  final second = {
    ...first as Map<String, dynamic>,
    'id': 'refresh',
    'needs': [first['id']],
    'behavior': 'Clear the reason on refresh.',
  };
  draft['slices'].add(second);
  final plan = orderPrp(order, draft);
  if (plan['schema'] != 'delivery.prp.v1' ||
      plan['orderHash'] != order['sha256'] ||
      plan['commit'] != order['commit'] ||
      plan['slices'].last['needs'].single != first['id']) {
    throw StateError('Lost order provenance or dependencies.');
  }
  reject(() => orderPrp({...order, 'goal': 'changed'}, draft));
  reject(() => orderPrp(order, {...draft, 'orderHash': 'old'}));
  reject(() => orderPrp(order, {...draft, 'events': []}));
  for (final change in [
    {'red': ' '},
    {'priority': 6},
    {
      'needs': ['refresh'],
    },
    {'id': first['id']},
    {'behavior': 'x' * 2001},
  ]) {
    reject(
      () => orderPrp(order, {
        ...draft,
        'slices': [
          first,
          {...second, ...change},
        ],
      }),
    );
  }
  print('Order and PRP checks passed.');
}
