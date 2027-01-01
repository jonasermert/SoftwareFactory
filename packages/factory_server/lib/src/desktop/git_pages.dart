part of '../../factory_server.dart';

Future<RowData> commitPage(
  Directory root, {
  String? cursor,
  int limit = 50,
}) async {
  _allowed(limit >= 1 && limit <= 200, 'Page size 1 until 200');
  Future<String> git(List<String> args) => _inspectGit(root, [
    '--no-replace-objects',
    ...args,
  ], timeout: const Duration(seconds: 30));
  String start = 'HEAD';
  var offset = 0;
  if (cursor != null) {
    final mark = RegExp(r'^([a-f0-9]{40}|[a-f0-9]{64}):([0-9]{1,9})$')
        .firstMatch(cursor);
    _allowed(mark != null, 'Invalid side mark');
    start = mark![1]!;
    offset = int.parse(mark[2]!);
  }
  final head = await git(['rev-parse', '--verify', '$start^{commit}']);
  _allowed(cursor == null || start == head, 'Invalid starting status');
  final text = await git([
    'rev-list',
    '--parents',
    '--timestamp',
    '--skip=$offset',
    '--max-count=${limit + 1}',
    head,
    '--',
  ]);
  final lines = const LineSplitter().convert(text);
  final rows = <RowData>[];
  for (final line in lines.take(limit)) {
    final [time, commit, ...parents] = line.split(' ');
    rows.add({
      'commit': commit,
      'parents': parents,
      'timestamp': int.parse(time),
    });
  }
  return {
    'head': head,
    'commits': rows,
    'next': lines.length > limit ? '$head:${offset + limit}' : null,
  };
}

RowData phaseQueueExport(File source) => reports.phaseQueue(
  decodeUniqueJson(_featureText(source, 8 * 1024 * 1024)) as List,
);
