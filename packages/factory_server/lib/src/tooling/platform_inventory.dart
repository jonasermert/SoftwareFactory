part of '../../factory_server.dart';

// File and tool access is restricted to local CLI calls. Dashboard submissions
// can only evaluate the explicit JSON representation of an inventory.
Directory _platformRoot(String path) {
  final root = Directory(path);
  _allowed(root.existsSync() && !FileSystemEntity.isLinkSync(root.path));
  return Directory(root.resolveSymbolicLinksSync());
}

RowData _appleProperties(File file) {
  _allowed(
    file.existsSync() && _unlinked(file) && file.lengthSync() <= 4194304,
  );
  final data = file.readAsBytesSync(), parser = PlistParser();
  final values =
      data.length >= 8 &&
          ascii.decode(data.sublist(0, 8), allowInvalid: true) == 'bplist00'
      ? parser.parseBytes(data)
      : parser.parse(utf8.decode(data), typeDetection: false);
  return Map<String, dynamic>.from(values);
}

Future<RowData> inspectAppleProducts(String path) async {
  final root = _platformRoot(path);
  final data = _appleProperties(File(p.join(root.path, 'Info.plist')));
  final folder = Directory(p.join(root.path, 'Products'));
  final targets = <RowData>[];
  final paths = <String>[];
  if (folder.existsSync()) {
    _allowed(_unlinked(folder));
    await for (final entity in folder.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is Directory &&
          ['.app', '.appex'].contains(p.extension(entity.path)) &&
          _unlinked(entity)) {
        paths.add(entity.path);
      }
    }
  }
  for (final path in paths.sorted()) {
    var file = File(p.join(path, 'Info.plist'));
    if (!file.existsSync()) file = File(p.join(path, 'Contents', 'Info.plist'));
    final properties =
        file.existsSync() &&
            _unlinked(file) &&
            p.isWithin(folder.path, file.resolveSymbolicLinksSync())
        ? _appleProperties(file)
        : <String, dynamic>{};
    targets.add({
      'name': p.basename(path),
      'version': properties['CFBundleVersion'],
    });
  }
  final props = Map<String, dynamic>.from(data['ApplicationProperties'] as Map);
  return lab.appleArchive({'ApplicationProperties': props}, targets);
}

Future<RowData> _nativeAppleTools() async {
  if (!Platform.isMacOS) return lab.appleTools('', [], {});
  Future<String> read(String tool, List<String> args) async {
    final output = StringBuffer();
    final code =
        await LocalProcesses(
          (s, {required isError}) {
            if (!isError && output.length < 4194304) output.write(s);
          },
          environment: checkEnvironment(Platform.environment),
          inherit: false,
        ).run(
          Command('.', ['/usr/bin/$tool', ...args]),
          Directory.current,
          const Duration(seconds: 30),
          Cancellation(),
        );
    _allowed(code == 0 && output.length < 4194304);
    return output.toString().trim();
  }

  final developer = await read('xcode-select', ['-p']);
  final sdks = const LineSplitter().convert(
    await read('xcodebuild', ['-showsdks']),
  );
  final data = decodeUniqueJson(
    await read('xcrun', ['simctl', 'list', 'devices', 'available', '-j']),
  );
  return lab.appleTools(developer, sdks, data['devices']);
}

Future<RowData> validateAndroidBundle(
  String jar,
  String archive, {
  required bool trusted,
}) async {
  _allowed(trusted);
  final tool = File(jar).resolveSymbolicLinksSync(),
      file = File(archive).resolveSymbolicLinksSync();
  _allowed(
    p.extension(tool) == '.jar' &&
        p.extension(file) == '.aab' &&
        File(tool).existsSync() &&
        File(file).existsSync(),
  );
  final java = _tool(Platform.isWindows ? 'java.exe' : 'java');
  _allowed(java != null);
  final errors = StringBuffer(), output = StringBuffer();
  final code =
      await LocalProcesses(
        (s, {required isError}) {
          final buffer = isError ? errors : output;
          if (buffer.length < 65536) buffer.write(s);
        },
        environment: checkEnvironment(Platform.environment),
        inherit: false,
      ).run(
        Command('.', [java!, '-jar', tool, 'validate', '--bundle=$file']),
        Directory.current,
        const Duration(seconds: 60),
        Cancellation(),
      );
  final result = lab.androidBundle(p.basename(file), code);
  if (result['validated'] == false) {
    final lines = const LineSplitter().convert(
      (errors.isEmpty ? output : errors).toString(),
    );
    final message = lines
        .map((s) => s.trim())
        .firstWhere((s) => s.isNotEmpty, orElse: () => 'Bundle invalid');
    result.addAll({
      'stage': 'bundletool validate',
      'exitCode': code,
      'reason': String.fromCharCodes(message.runes.take(300)),
    });
  }
  return result;
}

/// Read the identity from one approved local APK. Never install it or
/// infer installation evidence from a successful manifest query.
Future<RowData> inspectAndroidApk(
  File apk,
  File analyzer,
  String expected,
  RowData proofs, {
  required bool trusted,
  Future<String> Function(List<String> argv)? invoke,
}) async {
  _allowed(
    trusted &&
        p.extension(apk.path) == '.apk' &&
        RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(?:\.[a-zA-Z][a-zA-Z0-9_]*)+$')
            .hasMatch(expected),
  );
  _allowed(_featureType(apk.path) == FileSystemEntityType.file);
  final path = apk.resolveSymbolicLinksSync();
  final tool = analyzer.resolveSymbolicLinksSync();
  _allowed(File(tool).existsSync());
  final digest = await _labHash(apk);
  final argv = [tool, 'manifest', 'application-id', path];
  final actual = (await (invoke ?? _runApkAnalyzer)(argv)).trim();
  _allowed(
    _featureType(apk.path) == FileSystemEntityType.file &&
        apk.resolveSymbolicLinksSync() == path &&
        await _labHash(apk) == digest,
    'APK changed during inspection',
  );
  final invalid = lab.androidProofGaps(digest, proofs);
  return {
    'applicationId': actual,
    'expected': expected,
    'sha256': digest,
    'invalid': invalid,
    'identityMatches': actual == expected,
    'passed': actual == expected && invalid.isEmpty,
  };
}

Future<String> _runApkAnalyzer(List<String> argv) async {
  final tool = argv.first;
  // Windows SDK launchers are batch files. Call the SDK's Java entry
  // point directly so the APK path never goes through cmd.exe.
  if (Platform.isWindows && p.extension(tool).toLowerCase() != '.exe') {
    _allowed(p.basename(tool).toLowerCase() == 'apkanalyzer.bat');
    final home = p.dirname(p.dirname(tool));
    final jar = p.join(home, 'lib', 'apkanalyzer-classpath.jar');
    final java = _tool('java.exe');
    _allowed(java != null && File(jar).existsSync());
    argv = [
      java!,
      '-Dcom.android.sdklib.toolsdir=$home',
      '-classpath',
      jar,
      'com.android.tools.apk.analyzer.ApkAnalyzerCli',
      ...argv.skip(1),
    ];
  }
  final output = StringBuffer();
  final environment = checkEnvironment(Platform.environment)
    ..removeWhere(
      (k, v) => const {
        'JAVA_OPTS',
        'APKANALYZER_OPTS',
        '_JAVA_OPTIONS',
        'JAVA_TOOL_OPTIONS',
        'JDK_JAVA_OPTIONS',
      }.contains(k.toUpperCase()),
    );
  final code =
      await LocalProcesses(
        (s, {required isError}) {
          if (!isError && output.length <= 65536) output.write(s);
        },
        environment: environment,
        inherit: false,
      ).run(
        Command('.', argv),
        Directory.current,
        const Duration(seconds: 60),
        Cancellation(),
      );
  _allowed(code == 0 && output.length <= 65536, 'APK analyzer failed');
  return output.toString();
}

Future<RowData> platformInventory(List<String> args) async {
  switch (args) {
    case ['xcode']:
      return _nativeAppleTools();
    case ['xcarchive', final path]:
      return inspectAppleProducts(path);
    case ['android', final path]:
      final root = _platformRoot(path);
      final files = <String>[];
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) files.add(p.relative(entity.path, from: root.path));
      }
      return lab.androidInventory(files..sort());
    case [
      'apk',
      final file,
      final analyzer,
      final id,
      final proofs,
      '--trusted',
    ]:
      return inspectAndroidApk(
        File(file),
        File(analyzer),
        id,
        decodeUniqueJson(await File(proofs).readAsString()) as RowData,
        trusted: true,
      );
    case ['bundle', final jar, final file, '--trusted']:
      return validateAndroidBundle(jar, file, trusted: true);
    default:
      throw const FormatException();
  }
}
