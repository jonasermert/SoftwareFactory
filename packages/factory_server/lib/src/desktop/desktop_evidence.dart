part of '../../factory_server.dart';

Future<RowData> desktopObservations(List<String> args) async {
  Future<RowData> load(String path) async =>
      decodeUniqueJson(await File(path).readAsString()) as RowData;
  switch (args) {
    case ['observe', final path, final digest, final plan]:
      _allowed(_featureType(path) == FileSystemEntityType.file);
      final kind = reports.desktopProfile(Platform.environment, _labHost);
      return reports.desktopObservation(
        profile: kind,
        name: p.basename(path),
        original: digest,
        current: await _labHash(File(path)),
        plan: await load(plan),
      );
    case ['compare', ...final paths]:
      return reports.compareDesktopObservations([
        for (final path in paths) await load(path),
      ]);
    default:
      throw const FormatException();
  }
}

// Read the command name without evaluating any arguments, expansions or
// desktop field codes. Reject unterminated quotes even in a later argument.
String _desktopExecutable(String command) {
  String? quote, first;
  final token = StringBuffer();
  var active = false;
  for (var i = 0; i < command.length; i++) {
    final c = command[i];
    if (quote == null && c.trim().isEmpty) {
      if (active) {
        first ??= token.toString();
        token.clear();
        active = false;
      }
      continue;
    }
    active = true;
    if (quote == c) {
      quote = null;
      continue;
    }
    if (quote == null && (c == '"' || c == "'")) {
      quote = c;
      continue;
    }
    if (c == r'\' && quote != "'") {
      _allowed(++i < command.length);
      if (quote == '"' && !['"', r'\'].contains(command[i])) token.write(c);
      token.write(command[i]);
    } else {
      token.write(c);
    }
  }
  _allowed(quote == null);
  return first ?? token.toString();
}

Map<String, String> _desktopEntry(String contents) {
  final sections = <String, Map<String, String>>{};
  Map<String, String>? fields;
  String? last;
  var indent = 0;
  for (final line in const LineSplitter().convert(contents)) {
    final raw = line.trim();
    if (raw.isEmpty || raw.startsWith('#') || raw.startsWith(';')) continue;
    final offset = line.length - line.trimLeft().length;
    if (fields != null && last != null && offset > indent) {
      fields[last] = '${fields[last]}\n$raw';
      continue;
    }
    if (raw.startsWith('[') && raw.endsWith(']')) {
      final section = raw.substring(1, raw.length - 1);
      _allowed(section.isNotEmpty && !sections.containsKey(section));
      fields = sections[section] = {};
      last = null;
      continue;
    }
    final pos = raw.indexOf(RegExp('[:=]'));
    _allowed(pos > 0 && fields != null);
    final key = raw.substring(0, pos).trim().toLowerCase();
    _allowed(!fields!.containsKey(key));
    fields[key] = raw.substring(pos + 1).trim();
    last = key;
    indent = offset;
  }
  _allowed(sections.containsKey('Desktop Entry'));
  final entry = {...?sections['DEFAULT'], ...sections['Desktop Entry']!};
  _allowed(entry.containsKey('exec') && entry.containsKey('type'));
  return entry;
}

Future<String> _elfOutput(String tool, List<String> args) async {
  final path = _tool(tool);
  _allowed(path != null);
  final output = StringBuffer();
  final result =
      await LocalProcesses(
        (chunk, {required isError}) {
          if (!isError && output.length <= 16777216) output.write(chunk);
        },
        inherit: false,
        environment: checkEnvironment(Platform.environment)..['LC_ALL'] = 'C',
      ).run(
        Command('.', [path!, ...args]),
        Directory.current,
        const Duration(seconds: 15),
        Cancellation(),
      );
  _allowed(result == 0 && output.length <= 16777216);
  return output.toString();
}

bool _executableOnLinux(String path) {
  final access = ffi.DynamicLibrary.process()
      .lookupFunction<
        ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Int32),
        int Function(ffi.Pointer<Utf8>, int)
      >('access');
  return using((arena) => access(path.toNativeUtf8(allocator: arena), 1) == 0);
}

/// Inspect direct imports only. Neither ldd nor the executable is run.
Future<RowData> inspectLinuxDesktop(
  Directory bundle,
  String executable,
  File desktop, {
  Set<String>? system,
}) async {
  _allowed(Platform.isLinux);
  final root = bundle.resolveSymbolicLinksSync();
  String inside(String path) {
    final actual = File(path).resolveSymbolicLinksSync();
    _allowed(p.isWithin(root, actual) && File(actual).existsSync());
    return actual;
  }

  final target = inside(p.join(root, executable));
  final entry = _desktopEntry(await desktop.readAsString());
  final cmd = _desktopExecutable(entry['exec']!);
  final matches =
      entry['type'] == 'Application' &&
      p.isAbsolute(cmd) &&
      File(cmd).existsSync() &&
      File(cmd).resolveSymbolicLinksSync() == target &&
      _executableOnLinux(target);
  final folder = Directory(p.join(root, 'lib'));
  _allowed(!FileSystemEntity.isLinkSync(folder.path));
  final local = <String, String>{};
  if (folder.existsSync()) {
    for (final child in folder.listSync(followLinks: false)) {
      final name = p.basename(child.path);
      if (name.contains('.so')) local[name] = inside(child.path);
    }
  }
  final available =
      system ??
      {
        for (final line in const LineSplitter().convert(
          await _elfOutput('ldconfig', ['-p']),
        ))
          if (line.contains('=>')) line.trim().split(RegExp(r'\s+')).first,
      };
  final needed = <String, List<String>>{};
  final missing = <String>{};
  final locations = {
    p.relative(target, from: root): target,
    for (final key in local.keys.sorted()) 'lib/$key': local[key]!,
  };
  for (final item in locations.entries) {
    final output = await _elfOutput('readelf', ['-d', item.value]);
    final deps = RegExp(r'\(NEEDED\).*?\[(.*?)\]')
        .allMatches(output)
        .map((m) => m[1]!)
        .toSet();
    needed[item.key] = deps.sorted();
    missing.addAll(
      deps.where(
        (name) => !local.containsKey(name) && !available.contains(name),
      ),
    );
  }
  return {
    'execMatches': matches,
    'needed': needed,
    'missing': missing.sorted(),
    'passed': matches && missing.isEmpty,
  };
}

RowData desktopEntitlements(File source) {
  final file = File(source.resolveSymbolicLinksSync());
  _allowed(file.lengthSync() <= 4194304);
  final data = file.readAsBytesSync();
  // plist_parser also returns a map for top-level lists. Require a real
  // dictionary before interpreting any values as permissions.
  if (data.length >= 40 &&
      ascii.decode(data.take(8).toList(), allowInvalid: true) == 'bplist00') {
    final trailer = data.buffer.asByteData(data.length - 32);
    final width = trailer.getUint8(6);
    final offset = trailer.getUint64(24) + width * trailer.getUint64(16);
    _allowed(
      width >= 1 &&
          width <= 8 &&
          offset >= 8 &&
          offset + width <= data.length - 32,
    );
    final index = data
        .sublist(offset, offset + width)
        .fold<int>(0, (n, b) => n * 256 + b);
    _allowed(index >= 8 && index < data.length - 32 && data[index] >> 4 == 13);
  } else {
    final root = XmlDocument.parse(utf8.decode(data)).rootElement;
    _allowed(
      root.name.local == 'plist' &&
          root.childElements.single.name.local == 'dict',
    );
  }
  final values = _appleProperties(file);
  return {
    'sandbox': values['com.apple.security.app-sandbox'] == true,
    'fileAccess': [
      for (final e in values.entries)
        if (e.key.startsWith('com.apple.security.files.') && e.value == true)
          e.key,
    ]..sort(),
  };
}
