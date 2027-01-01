import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;

/// Read only the DOS header and the PE signature and COFF machine field.
/// No bundle executable or DLL is ever loaded into this process.
String machine(File file) {
  final stream = file.openSync();
  try {
    ByteData read(int count, String what) {
      final bytes = stream.readSync(count);
      if (bytes.length != count) throw FormatException(what);
      return ByteData.sublistView(bytes);
    }

    final dos = read(64, 'DOS header');
    if (dos.getUint16(0) != 0x4d5a) throw const FormatException('DOS header');
    final offset = dos.getUint32(60, Endian.little);
    if (offset < 64 || offset > stream.lengthSync() - 24)
      throw const FormatException('PE offset');
    stream.setPositionSync(offset);
    final pe = read(6, 'PE header');
    if (pe.getUint32(0) != 0x50450000) throw const FormatException('PE header');
    return switch (pe.getUint16(4, Endian.little)) {
      0x8664 => 'x64',
      0xaa64 => 'arm64',
      0x14c => 'x86',
      _ => throw const FormatException('machine'),
    };
  } finally {
    stream.closeSync();
  }
}

Future<String> _dump(List<String> argv) async {
  final text = StringBuffer();
  final processes = LocalProcesses((chunk, {required isError}) {
    if (!isError) text.write(chunk);
  });
  final code = await processes.run(
    Command('.', argv),
    Directory.current,
    const Duration(seconds: 60),
    Cancellation(),
  );
  if (code != 0) throw StateError('objdump failed with exit code $code');
  return text.toString();
}

void _regular(File file) {
  if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
          FileSystemEntityType.file ||
      !p.equals(file.resolveSymbolicLinksSync(), file.path)) {
    throw const FormatException('executable');
  }
}

Future<String> _digest(File file) async {
  _regular(file);
  return (await sha256.bind(file.openRead()).single).toString();
}

Future<Map<String, dynamic>> inspectBundle(
  Directory bundle,
  Map<String, dynamic> plan, {
  Future<String> Function(List<String>) invoke = _dump,
}) async {
  final root = Directory(bundle.resolveSymbolicLinksSync());
  final name = plan['executable'];
  if (name is! String ||
      p.windows.basename(name) != name ||
      p.windows.isAbsolute(name) ||
      name.contains(':') ||
      p.extension(name).toLowerCase() != '.exe') {
    throw const FormatException('executable');
  }
  final file = File(p.join(root.path, name));
  final digest = await _digest(file);
  final architecture = machine(file);
  Future<Set<String>> dependencies(File module) async {
    final output = await invoke(['objdump', '-p', module.path]);
    final names = <String>{};
    final pattern = RegExp(r'^\s*DLL Name:(.*)$', caseSensitive: false);
    for (final line in const LineSplitter().convert(output)) {
      final match = pattern.firstMatch(line);
      if (match == null) continue;
      final library = match[1]!.trim().toLowerCase();
      if (library.isEmpty ||
          library == '.' ||
          library == '..' ||
          p.windows.basename(library) != library ||
          library.contains(':') ||
          library.contains('\x00')) {
        throw const FormatException('invalid import');
      }
      names.add(library);
    }
    // A data-only DLL may have no import table. An empty tool result
    // must not stand in for a valid PE inspection.
    if (names.isEmpty &&
        (module == file ||
            !RegExp(r'\bfile format pei-\S+').hasMatch(output))) {
      throw const FormatException('no imports');
    }
    return names;
  }

  final imports = await dependencies(file);
  final local = <String, FileSystemEntity>{};
  final ambiguous = <String>{};
  await for (final entry in root.list(followLinks: false)) {
    final library = p.basename(entry.path).toLowerCase();
    if (!library.endsWith('.dll')) continue;
    if (local.containsKey(library)) ambiguous.add(library);
    local[library] = entry;
  }
  // Resolve only files reachable from the EXE. The queue handles cycles
  // and a DLL imported by two plugins needs just one inspection.
  final pending = imports.toList();
  final visited = <String>{};
  final external = <String>{};
  final blocked = <String>{};
  final inspected = <File, String>{file: digest};
  while (pending.isNotEmpty) {
    final library = pending.removeLast();
    if (!visited.add(library)) continue;
    final entry = local[library];
    if (entry == null) {
      external.add(library);
      continue;
    }
    if (entry is! File || ambiguous.contains(library)) {
      blocked.add(library);
      continue;
    }
    inspected[entry] = await _digest(entry);
    if (machine(entry) != architecture) {
      blocked.add(library);
      continue;
    }
    pending.addAll(await dependencies(entry));
  }
  final candidates = <Map<String, dynamic>>[];
  final eligible = <String>[];
  if (plan['images'] is! List) throw const FormatException('images');
  for (final vm in plan['images'] as List) {
    if (vm is! Map) throw const FormatException('image');
    final sha = vm['sha256'];
    if (vm['arch'] != architecture ||
        vm['clean'] != true ||
        vm['admin'] != false ||
        sha is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha) ||
        vm['approved'] != sha)
      continue;
    final libraries = vm['libraries'];
    if (vm['name'] is! String ||
        libraries is! List ||
        !libraries.every((item) => item is String)) {
      throw const FormatException('inventory');
    }
    final system = libraries
        .cast<String>()
        .map((item) => item.toLowerCase())
        .toSet();
    final missing = external.difference(system).union(blocked).toList()..sort();
    candidates.add({'image': vm['name'], 'missing': missing, 'digest': sha});
    if (missing.isEmpty) eligible.add(vm['name']);
  }
  for (final entry in inspected.entries) {
    if (await _digest(entry.key) != entry.value) {
      throw const FormatException('bundle changed during inspection');
    }
  }
  return {
    'architecture': architecture,
    'executable': digest,
    'imports': imports.toList()..sort(),
    'candidates': candidates,
    'eligible': eligible,
  };
}

Future<void> main(List<String> args) async {
  const usage = 'dart run tools/windows/windows_bundle.dart BUNDLE INVENTORY.json';
  if (args.contains('-h') || args.contains('--help')) {
    stdout.writeln(usage);
    stdout.writeln(
      'Compare the executable and local DLLs with approved VM inventories without starting the bundle.',
    );
    return;
  }
  if (args.firstOrNull == '--') args = args.skip(1).toList();
  if (args.length != 2) {
    stderr.writeln(usage);
    exitCode = 2;
    return;
  }
  try {
    final plan = decodeUniqueJson(await File(args.last).readAsString());
    if (plan is! Map<String, dynamic>) throw const FormatException('inventory');
    final result = await inspectBundle(Directory(args.first), plan);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    if ((result['eligible'] as List).isEmpty) exitCode = 1;
  } catch (error) {
    stderr.writeln('Cannot inspect Windows bundle (${error.runtimeType})');
    exitCode = 1;
  }
}
