part of '../../factory_server.dart';

typedef Symbolizer = Future<String> Function(List<String> args);

Future<String> _symbolize(List<String> args) async {
  final sdk = _FlutterInstall.read('local=${_installedFlutter().path}');
  final stdoutBytes = BytesBuilder();
  final code = await _trialExec(
    sdk.dart,
    [sdk.snapshot, '--suppress-analytics', ...args],
    sdk.root,
    120,
    onBytes: (data, {required isError}) {
      if (!isError && stdoutBytes.length <= 16777216) stdoutBytes.add(data);
    },
  );
  _allowed(
    code == 0 && stdoutBytes.length <= 16777216,
    'Cannot symbolize stack trace',
  );
  return utf8.decode(stdoutBytes.takeBytes());
}

/// Return frame numbers and source basenames only. Never include a path,
/// function name, exception message or tool diagnostic in the report.
Future<RowData> symbolizeCrash(
  File trace,
  File symbols,
  String build,
  RowData manifest, {
  Symbolizer invoke = _symbolize,
}) async {
  _allowed(
    build.isNotEmpty &&
        manifest['build'] == build &&
        _featureType(trace.path) == FileSystemEntityType.file &&
        _featureType(symbols.path) == FileSystemEntityType.file &&
        trace.lengthSync() <= 2097152 &&
        await _labHash(symbols) == manifest['sha256'],
    'Check build and files',
  );
  final output = await invoke([
    'symbolize',
    '-i',
    trace.resolveSymbolicLinksSync(),
    '-d',
    symbols.resolveSymbolicLinksSync(),
  ]);
  _allowed(
    await _labHash(symbols) == manifest['sha256'],
    'Symbol file changed',
  );
  final number = RegExp(r'^\s*#(\d+)\b');
  final file = RegExp(r'(?:[/\\( ]|^)([a-zA-Z0-9_]+\.dart:\d+(?::\d+)?)\b');
  final frames = <RowData>[];
  for (final line in const LineSplitter().convert(output)) {
    final match = number.firstMatch(line);
    if (match == null) continue;
    frames.add({
      'index': int.parse(match[1]!),
      'location': file.firstMatch(line)?[1],
    });
  }
  _allowed(frames.isNotEmpty, 'No frames');
  return {
    'frames': frames,
    'unresolved': [
      for (final frame in frames)
        if (frame['location'] == null) frame['index'],
    ],
  };
}

RowData reproduceCrash(
  Directory destination,
  String sdk,
  String scenario,
  List<dynamic> values,
) {
  _allowed(
    RegExp(r'^3\.\d{1,3}\.\d{1,3}$').hasMatch(sdk) && values.length <= 64,
    'Check Dart SDK and inputs',
  );
  final samples = [
    for (final value in values)
      switch (value) {
        String() => 'sample',
        int() => 1,
        double() => 1.5,
        bool() => false,
        List() => [],
        Map() => {},
        null => null,
        _ => throw const FormatException(),
      },
  ];
  final statement = switch (scenario) {
    'index' => 'print(values[values.length]);',
    'type' when samples.isNotEmpty && samples.first is! String =>
      'print(values.first as String);',
    _ => throw const FormatException('Check scenario and first input'),
  };
  final target = destination.absolute;
  _allowed(
    _featureType(target.path) == FileSystemEntityType.notFound,
    'Destination exists',
  );
  final temp = target.parent.createTempSync('.crash-');
  try {
    final folder = Directory(p.join(temp.path, 'repro'))..createSync();
    _protect(folder.path, 0x1c0);
    File(p.join(folder.path, 'pubspec.yaml')).writeAsStringSync(
      "name: synthetic_repro\npublish_to: none\nenvironment:\n  sdk: '$sdk'\n",
    );
    final main = File(p.join(folder.path, 'bin', 'main.dart'));
    main.createSync(recursive: true, exclusive: true);
    main.writeAsStringSync(
      'void main() {\n  final values = <Object?>${lab.canonicalEvidenceJson(samples)};\n  $statement\n}\n',
    );
    _moveNew(folder, target);
  } finally {
    temp.deleteSync(recursive: true);
  }
  return {'sdk': sdk, 'scenario': scenario, 'count': values.length};
}
