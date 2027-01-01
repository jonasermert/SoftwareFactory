part of '../../factory_server.dart';

const _windowsAssets = {
  'SoftwareFactory-Setup-x64.exe',
  'SoftwareFactory-Windows-x64.zip',
  'SHA256SUMS.txt',
};
const _component = r'(0|[1-9][0-9]{0,8})';
final _windowsVersion = RegExp(
  '^$_component\\.$_component\\.$_component(?:-rc\\.$_component)?\$',
);

int _compareVersionParts(List<int> a, List<int> b) {
  for (var i = 0; i < a.length; i++) {
    final delta = a[i].compareTo(b[i]);
    if (delta != 0) return delta;
  }
  return 0;
}

List<int> _versionParts(String version) {
  final match = _windowsVersion.firstMatch(version);
  if (match == null) throw const FormatException('Invalid Windows version');
  return [
    for (var i = 1; i <= 3; i++) int.parse(match[i]!),
    if (match[4] == null) 1 else 0,
    int.parse(match[4] ?? '0'),
  ];
}

String installedWindowsVersion(Directory root) {
  final file = File(
    p.join(root.path, 'apps', 'factory_windows', 'pubspec.yaml'),
  );
  if (!file.existsSync() ||
      FileSystemEntity.isLinkSync(file.path) ||
      file.lengthSync() > 262144)
    throw const CheckFailure('storage');
  final version = (loadYaml(file.readAsStringSync())['version'] as String)
      .split('+')
      .first;
  _versionParts(version);
  return version;
}

Future<RowData> checkWindowsUpdates(
  DesktopClient client,
  String local,
  bool previews,
) async {
  final installed = _versionParts(local);
  String? latest;
  for (var page = 1; page <= 10; page++) {
    final items = await client.api(
      'repos/jonasermert/softwarefactory/releases?per_page=100&page=$page',
    );
    if (items is! List || items.length > 100)
      throw const ProviderProblem('incomplete');
    for (final item in items) {
      final tag = item['tag_name'];
      if (item['draft'] != false ||
          tag is! String ||
          !tag.startsWith('windows-v'))
        continue;
      final version = tag.substring('windows-v'.length);
      if (!_windowsVersion.hasMatch(version)) continue;
      final preview = version.contains('-rc.');
      if (item['prerelease'] != preview || (preview && !previews)) continue;
      final names = {
        for (final asset in item['assets'])
          if (asset['state'] == 'uploaded' &&
              asset['size'] is int &&
              asset['size'] > 0)
            asset['name'],
      };
      if (names.containsAll(_windowsAssets) &&
          (latest == null ||
              _compareVersionParts(
                    _versionParts(version),
                    _versionParts(latest),
                  ) >
                  0))
        latest = version;
    }
    if (items.length < 100) {
      if (latest == null) return {'status': 'empty'};
      return {
        'status': _compareVersionParts(_versionParts(latest), installed) > 0
            ? 'available'
            : 'current',
        'latest': latest,
      };
    }
  }
  throw const ProviderProblem('incomplete');
}

class DesktopUpdates {
  DesktopUpdates(this.app, {DesktopClient Function()? client})
    : _client =
          client ??
          (() => app.signIn == null
              ? app.catalog.client()
              : app.signIn!.connection());
  final Dashboard app;
  final DesktopClient Function() _client;
  Future<void>? running;
  int? _owner;
  RowData _result = {};

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final actor = await identity(), sid = actor['sid'], action = data['action'];
    if (!app.desktopMode || actor['role'] != 'admin' || sid is! int)
      throw const Denied();
    if (action != 'version') {
      _require(action == 'check' || action == 'status');
      final rows = await app.db.rows(
        "SELECT body FROM operations WHERE kind='run'",
      );
      if (app.checks.busy ||
          rows.any(
            (row) => [
              'running',
              'cancelling',
            ].contains(jsonDecode(row['body'])['state']),
          ))
        return {'status': 'deferred'};
      final current = await identity();
      if (current['sid'] != sid || current['role'] != 'admin')
        throw const Denied();
    }
    final version = installedWindowsVersion(app.index.root);
    final response = <String, dynamic>{'installed': version, 'status': 'idle'};
    if (action == 'version') return response;
    if (running != null)
      return {...response, 'status': _owner == sid ? 'checking' : 'busy'};
    if (action == 'status') return {...response, if (_owner == sid) ..._result};
    final previews = data['previews'];
    _require(previews is bool);
    _owner = sid;
    _result = {};
    final DesktopClient client;
    try {
      client = _client();
    } on ProviderProblem catch (e) {
      _result = {'status': e.code};
      return {...response, ..._result};
    }
    Future<void> check() async {
      try {
        _result = await checkWindowsUpdates(client, version, previews);
      } on ProviderProblem catch (e) {
        _result = {'status': e.code};
      } catch (_) {
        _result = {'status': 'incomplete'};
      }
      _result['checked'] = _reportTime(app.access.now());
    }

    running = check().whenComplete(() {
      running = null;
    });
    return {...response, 'status': 'checking'};
  }
}
