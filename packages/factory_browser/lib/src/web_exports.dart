part of '../fresh_profile.dart';

Future<String> _download(Page page, String label, String expected) async {
  final (file, _) = await (
    page.waitForDownload(),
    page.getByRole('button', name: label, exact: true).click(),
  ).wait;
  final path = await file.path();
  if (path == null ||
      await file.failure() != null ||
      file.suggestedFilename() != expected) {
    throw StateError('Unexpected $label download');
  }
  final result = await File(path).readAsString();
  if (result.isEmpty) throw StateError('Empty $label download');
  return result;
}

Future<void> _analyticsDownloads(Page page) async {
  final (response, _) = await (
    page.waitForResponse(
      predicate: (r) => Uri.parse(r.url()).path == '/api/analytics',
    ),
    page.getByRole('button', name: 'Analysis', exact: true).click(),
  ).wait;
  if (response.status() != 200) throw StateError('Analysis request failed');
  final data = await response.json();
  final csv = await _download(page, 'CSV', 'factory-analytics.csv');
  final json = await _download(page, 'JSON', 'factory-analytics.json');
  if (csv != data['csv'] ||
      jsonEncode(jsonDecode(json)) != jsonEncode(data['report'])) {
    throw StateError('Export did not match the visible analytics response');
  }
  await page.getByRole('button', name: 'Overview', exact: true).click();
}

Future<void> _setupDownload(Page page) async {
  final (response, _) = await (
    page.waitForResponse(
      predicate: (r) =>
          Uri.parse(r.url()).path == '/api/overview' &&
          r.request().postDataJSON()['action'] == 'setupCheck',
    ),
    page.getByRole('button', name: 'Check again', exact: true).click(),
  ).wait;
  if (response.status() != 200) throw StateError('Setup request failed');
  final server = await response.json();
  final data = jsonDecode(
    await _download(page, 'Export diagnostics', 'factory-setup.json'),
  ) as Map;
  if (data.length != 5 ||
      data['schema'] != 'softwarefactory.setup.v1' ||
      data['host'] != 'server' ||
      data['at'] != server['at'] ||
      DateTime.tryParse(data['at']) == null) {
    throw StateError('Unexpected diagnostic export');
  }
  void codes(String key, List<String> expected) {
    final rows = data[key] as List;
    if (rows.length != expected.length)
      throw StateError('Unexpected $key length');
    for (final (i, row) in rows.indexed) {
      if (row is! Map ||
          row.length != 2 ||
          row['id'] != expected[i] ||
          !const ['ok', 'optional', 'blocked'].contains(row['state']) ||
          (key == 'checks' && row['state'] != server['checks'][i]['state'])) {
        throw StateError('Expected only $key identifiers and states');
      }
    }
  }

  codes('checks', ['profile', 'board', 'reports']);
  codes('browser', ['session', 'files', 'downloads']);
}
