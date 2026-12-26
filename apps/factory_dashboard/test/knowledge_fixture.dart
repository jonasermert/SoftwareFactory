import 'dart:convert';

String sampleKnowledge(String key, String query) {
  const head = '13cb6c8fb79532b74cab9239fd7092b17ba13d72';
  const repo = 'jonasermert/softwarefactory';
  return jsonEncode({
    'status': 'ready',
    'meta': {
      'project': key,
      'head': head,
      'repository': repo,
      'files': 45,
      'chunks': 448,
    },
    'hits': [
      if (query.isNotEmpty) ...[
        {
          'path': 'scripts/evidence.py',
          'start': 30,
          'end': 33,
          'score': 0.2683,
          'url':
              'https://github.com/$repo/blob/$head/scripts/evidence.py#L30-L33',
          'text': 'if source is not None or not lines:\n    raise ValueError(”Incomplete or Empty Coverage”)")\ncovered = sum(lines.values())\ntotal = len(lines)',
        },
        {
          'path': 'README.md',
          'start': 1031,
          'end': 1031,
          'score': 0.142,
          'url': 'https://github.com/$repo/blob/$head/README.md#L1031-L1031',
          'text': 'Assign mandatory evidence, select gold, accessibility and integration tests, evaluate LCOV.',
        },
      ],
    ],
  });
}
