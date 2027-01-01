part of '../../factory_server.dart';

typedef EditorLocation = ({File file, int line, int column});
typedef EditorLauncher = Future<void> Function(
  String,
  Directory,
  EditorLocation?,
);

const _editors = ['idea64.exe', 'Cursor.exe'];

List<String> editorArguments(
  String editor,
  Directory root, [
  EditorLocation? point,
]) {
  _ensure(_editors.contains(editor), 'editor');
  if (point == null) return [root.path];
  _ensure(
    point.line > 0 &&
        point.column > 0 &&
        p.isWithin(root.path, point.file.path),
    'changed',
  );
  if (editor == 'Cursor.exe')
    return ['--goto', '${point.file.path}:${point.line}:${point.column}'];
  return [
    '--line',
    '${point.line}',
    '--column',
    '${point.column}',
    point.file.path,
  ];
}

String? _windowsEditor(String editor) {
  for (final key in ['LOCALAPPDATA', 'ProgramFiles']) {
    final path = Platform.environment[key];
    if (path == null || !p.isAbsolute(path)) continue;
    final base = key == 'LOCALAPPDATA' ? p.join(path, 'Programs') : path;
    if (editor == 'Cursor.exe') {
      final file = File(p.join(base, 'cursor', editor));
      if (file.existsSync()) return file.resolveSymbolicLinksSync();
      continue;
    }
    for (final parent in [p.join(base, 'JetBrains'), base]) {
      final dir = Directory(parent);
      if (!dir.existsSync()) continue;
      final installations =
          dir
              .listSync(followLinks: false)
              .whereType<Directory>()
              .where(
                (entry) => p.basename(entry.path).startsWith('IntelliJ IDEA'),
              )
              .toList()
            ..sort((a, b) => b.path.compareTo(a.path));
      for (final installation in installations) {
        final file = File(p.join(installation.path, 'bin', editor));
        if (file.existsSync()) return file.resolveSymbolicLinksSync();
      }
    }
  }
  return _tool(editor);
}

Future<void> _launchEditor(
  String editor,
  Directory dir,
  EditorLocation? point,
) async {
  final args = editorArguments(editor, dir, point);
  try {
    final cursor = editor == 'Cursor.exe';
    String? command;
    if (Platform.isMacOS) {
      command = '/usr/bin/open';
      args.insertAll(0, [
        point == null ? '-a' : '-na',
        cursor ? 'Cursor' : 'IntelliJ IDEA',
        if (point != null) '--args',
      ]);
    } else {
      command = Platform.isWindows
          ? _windowsEditor(editor)
          : _tool(cursor ? 'cursor' : 'idea');
    }
    if (command == null || !p.isAbsolute(command))
      throw const CheckFailure('editor');
    await Process.start(
      command,
      args,
      workingDirectory: p.dirname(command),
      mode: ProcessStartMode.detached,
    );
  } on IOException {
    throw const CheckFailure('editor');
  }
}

extension _EditorCommands on FlutterChecks {
  Future<RowData> _openEditor(
    String key,
    RowData data,
    Future<void> Function() authorize,
  ) async {
    final editor = data['editor'];
    _ensure(editor is String && _editors.contains(editor), 'editor');
    final state = await app._inspectFlutter(
      key,
      allowInitial: data['action'] == 'open',
    );
    final String directory = state['directory'];
    _ensure(directory == data['directory'], 'changed');
    final dir = Directory(directory);
    EditorLocation? location;
    if (data['action'] == 'source') {
      final findingRow = finding(key, data, directory);
      final point = _point(findingRow.$2, data);
      final file = _source(directory, point['file']);
      location = (
        file: file,
        line: point['line'] as int,
        column: point['column'] as int,
      );
    }
    await authorize();
    _ensure(
      app.links()[key] == state['path'] &&
          p.equals(dir.resolveSymbolicLinksSync(), directory),
      'changed',
    );
    if (location != null) {
      final file = location.file;
      _ensure(
        file.existsSync() &&
            p.equals(file.resolveSymbolicLinksSync(), file.path),
        'changed',
      );
    }
    await _editor(editor, dir, location);
    return {'ok': true};
  }
}
