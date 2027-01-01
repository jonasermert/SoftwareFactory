part of '../../factory_server.dart';

/// One cache per dashboard. Keep only the redacted projection. Project and
/// account filters are applied by the caller on each request.
class RunReportCache {
  RunReportCache(
    this.folder, {
    List<RowData> Function(Directory) load = recentRuns,
  }) : _load = load;
  final Directory folder;
  final List<RowData> Function(Directory) _load;
  Future<void> _tail = Future.value();
  String? _signature;
  List<RowData> _items = const [];

  Future<List<RowData>> read() {
    final request = _tail.then((_) => _read());
    _tail = request.then<void>((_) {}, onError: (Object _) {});
    return request;
  }

  Future<List<RowData>> _read() async {
    final signature = await _identify();
    if (signature != null && signature == _signature) return _items;
    _signature = null;
    final items = List<RowData>.unmodifiable(
      _load(folder).map(
        (row) => Map<String, dynamic>.unmodifiable({
          ...row,
          'steps': List<RowData>.unmodifiable(
            (row['steps'] as List).map(
              (s) => Map<String, dynamic>.unmodifiable(s),
            ),
          ),
          if (row['coverage'] != null)
            'coverage': Map<String, dynamic>.unmodifiable(row['coverage']),
        }),
      ),
    );
    // A concurrent replacement must never cache new output under the
    // preceding directory signature (or vice versa).
    if (signature != null && signature == await _identify()) {
      _items = items;
      _signature = signature;
    }
    return items;
  }

  Future<String?> _identify() async {
    try {
      if (!folder.existsSync()) return 'absent';
      final names =
          folder
              .listSync(followLinks: false)
              .whereType<File>()
              .where((file) => file.path.endsWith('.json'))
              .map((file) => p.basename(file.path))
              .toList()
            ..sort();
      if (names.isEmpty) return 'empty';
      final records = <Object>[];
      if (Platform.isWindows) {
        for (final name in names) {
          final file = File(p.join(folder.path, name));
          final id = await _storageIdentity(file);
          if (id == null) return null;
          final info = file.statSync();
          records.add([
            id.$1,
            id.$2,
            info.changed.microsecondsSinceEpoch,
            info.size,
            info.mode,
          ]);
        }
      } else if (Platform.isLinux || Platform.isMacOS) {
        // FileStat rounds timestamps and omits the inode. Batch bounded
        // argument lists. stat gets no shell, paths in its output or user
        // options. A missing utility disables caching without losing data.
        for (var i = 0; i < names.length; i += 64) {
          final chunk = names.skip(i).take(64);
          final result = await Process.run(
            '/usr/bin/stat',
            [
              if (Platform.isMacOS) ...[
                '-f',
                '%d:%i:%z:%.9Fm:%.9Fc:%p',
              ] else ...[
                '-c',
                '%d:%i:%s:%y:%z:%f',
                '--',
              ],
              for (final name in chunk) './$name',
            ],
            workingDirectory: folder.path,
            includeParentEnvironment: false,
            environment: const {'LC_ALL': 'C', 'TZ': 'UTC'},
          );
          if (result.exitCode != 0) return null;
          final lines = const LineSplitter().convert(result.stdout);
          if (lines.length != chunk.length) return null;
          records.addAll(lines);
        }
      } else {
        return null;
      }
      return _orderHash([names, records]);
    } on FileSystemException {
      return null;
    } on ProcessException {
      return null;
    } on FormatException {
      return null;
    }
  }
}
