import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../windows/windows_bundle.dart';

Uint8List pe([int architecture = 0x8664]) {
  final raw = Uint8List(100);
  ByteData.sublistView(raw)
    ..setUint16(0, 0x4d5a)
    ..setUint32(60, 64, Endian.little)
    ..setUint32(64, 0x50450000)
    ..setUint16(68, architecture, Endian.little);
  return raw;
}

void main() {
  late Directory root;
  late File app, dll;
  late Map<String, dynamic> vm;
  final digest = 'a' * 64;
  setUp(() {
    root = Directory(
      Directory.systemTemp
          .createTempSync('PE bundle ')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.delete(recursive: true));
    app = File(p.join(root.path, 'app.exe'))..writeAsBytesSync(pe());
    dll = File(p.join(root.path, 'flutter_windows.dll'))
      ..writeAsBytesSync(pe());
    vm = {
      'name': 'fresh',
      'arch': 'x64',
      'clean': true,
      'admin': false,
      'sha256': digest,
      'approved': digest,
      'libraries': <String>[],
    };
  });
  Future<String> dump(List<String> args) async {
    if (args.last == dll.path) return 'DLL Name: VCRUNTIME140.dll';
    expect(args, ['objdump', '-p', app.path]);
    return 'DLL Name: FLUTTER_WINDOWS.dll\nDLL Name: VCRUNTIME140.dll\nDLL NAME: vcruntime140.DLL';
  }

  Map<String, dynamic> plan() => {
    'executable': 'app.exe',
    'images': [
      vm,
      {...vm, 'admin': true},
      {...vm, 'clean': false},
      {...vm, 'arch': 'arm64'},
      {...vm, 'approved': 'b' * 64},
      {...vm, 'sha256': 'a' * 63, 'approved': 'a' * 63},
      {...vm, 'clean': 1},
      {...vm, 'admin': 0},
    ],
  };

  test(
    'walks only reachable DLLs once and reports missing nested imports',
    () async {
      final helper = File(p.join(root.path, 'Helper.DLL'))
        ..writeAsBytesSync(pe());
      File(p.join(root.path, 'unused.dll')).writeAsStringSync('unrelated');
      final inspected = <String>[];
      Future<String> dependency(List<String> args) async {
        final path = args.last;
        inspected.add(path);
        if (path == app.path) return dump(args);
        if (path == dll.path)
          return 'DLL Name: HELPER.dll\nDLL Name: VCRUNTIME140.dll';
        expect(path, helper.path);
        return 'DLL Name: Flutter_Windows.dll\nDLL Name: Extra Runtime.DLL';
      }

      vm['libraries'] = ['vcruntime140.dll'];
      final report = await inspectBundle(root, plan(), invoke: dependency);
      expect(inspected, [app.path, dll.path, helper.path]);
      expect(report['imports'], ['flutter_windows.dll', 'vcruntime140.dll']);
      expect(report['eligible'], isEmpty);
      expect(report['candidates'].single['missing'], ['extra runtime.dll']);
      vm['libraries'] = ['VCRUNTIME140.dll', 'Extra Runtime.dll'];
      expect(
        (await inspectBundle(root, plan(), invoke: dependency))['eligible'],
        ['fresh'],
      );
    },
  );

  test(
    'an incompatible local file cannot fall back to the VM inventory',
    () async {
      dll.writeAsBytesSync(pe(0x14c));
      vm['libraries'] = ['flutter_windows.dll', 'VCRUNTIME140.dll'];
      final report = await inspectBundle(root, plan(), invoke: dump);
      expect(report['eligible'], isEmpty);
      expect(report['candidates'].single['missing'], ['flutter_windows.dll']);
    },
  );

  test(
    'rejects a changed library even when the executable is unchanged',
    () async {
      await expectLater(
        inspectBundle(
          root,
          plan(),
          invoke: (args) async {
            if (args.last == app.path) return dump(args);
            dll.writeAsBytesSync(pe()..[99] = 1);
            return 'DLL Name: kernel32.dll';
          },
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'a leaf DLL can have no imports but unreadable output fails closed',
    () async {
      vm['libraries'] = ['VCRUNTIME140.dll'];
      Future<Map> run(String output) => inspectBundle(
        root,
        plan(),
        invoke: (args) async {
          if (args.last == app.path) return dump(args);
          return output;
        },
      );
      expect(
        (await run(
          'flutter_windows.dll:     file format pei-x86-64\n',
        ))['eligible'],
        ['fresh'],
      );
      for (final output in [
        '',
        'DLL Name: ../outside.dll',
        'DLL Name: C:\\outside.dll',
        'DLL Name: ',
      ]) {
        await expectLater(run(output), throwsFormatException);
      }
    },
  );

  test('test_imports preserves the Windows bundle report and independent VM approval', () async {
    final result = await inspectBundle(root, plan(), invoke: dump);
    expect(result, {
      'architecture': 'x64',
      'executable': sha256.convert(pe()).toString(),
      'imports': ['flutter_windows.dll', 'vcruntime140.dll'],
      'candidates': [
        {
          'image': 'fresh',
          'missing': ['vcruntime140.dll'],
          'digest': digest,
        },
      ],
      'eligible': [],
    });
    vm['libraries'] = ['VCRUNTIME140.dll'];
    expect((await inspectBundle(root, plan(), invoke: dump))['eligible'], [
      'fresh',
    ]);
    app.writeAsStringSync('bad');
    expect(() => machine(app), throwsFormatException);
  });

  test(
    'three machine types and rejected offsets, signatures and machine codes',
    () {
      for (final entry in {
        0x8664: 'x64',
        0x14c: 'x86',
        0xaa64: 'arm64',
      }.entries) {
        app.writeAsBytesSync(pe(entry.key));
        expect(machine(app), entry.value);
      }
      for (final bytes in [
        pe()..[0] = 0,
        pe()..[60] = 63,
        pe()..[60] = 77,
        pe()..[64] = 0,
        pe(0),
        pe().sublist(0, 87),
      ]) {
        app.writeAsBytesSync(bytes);
        expect(() => machine(app), throwsFormatException);
      }
    },
  );

  test(
    'mismatched and unrelated libraries do not supply a required DLL',
    () async {
      dll.writeAsBytesSync(pe(0x14c));
      File(p.join(root.path, 'unrelated.dll')).writeAsStringSync('unrelated');
      vm['libraries'] = ['vcruntime140.dll'];
      final report = await inspectBundle(root, plan(), invoke: dump);
      expect(report['eligible'], isEmpty);
      expect(report['candidates'].single['missing'], ['flutter_windows.dll']);
    },
  );

  test(
    'reject directory components, empty imports and changed files',
    () async {
      for (final name in [
        '../app.exe',
        r'..\app.exe',
        app.path,
        'app.exe:alt.exe',
        'file.dll',
      ]) {
        await expectLater(
          inspectBundle(root, {
            ...plan(),
            'executable': name,
          }, invoke: (_) async => fail('invalid executable reached objdump')),
          throwsFormatException,
        );
      }
      await expectLater(
        inspectBundle(root, plan(), invoke: (_) async => 'no import data'),
        throwsFormatException,
      );
      await expectLater(
        inspectBundle(
          root,
          plan(),
          invoke: (args) async {
            app.writeAsBytesSync(pe(0x14c));
            return dump(args);
          },
        ),
        throwsFormatException,
      );
    },
  );
  test('case collisions in a portable bundle block eligibility', () async {
    final other = File(p.join(root.path, 'FLUTTER_WINDOWS.DLL'));
    if (other.existsSync()) {
      markTestSkipped('Requires a case-sensitive filesystem');
      return;
    }
    other.writeAsBytesSync(pe());
    vm['libraries'] = ['vcruntime140.dll', 'flutter_windows.dll'];
    final report = await inspectBundle(root, plan(), invoke: dump);
    expect(report['eligible'], isEmpty);
    expect(report['candidates'].single['missing'], ['flutter_windows.dll']);
  });

  test(
    'linked files cannot supply an executable or a local import',
    () async {
      dll.renameSync(p.join(root.path, 'source.bin'));
      Link(dll.path).createSync(p.join(root.path, 'source.bin'));
      vm['libraries'] = ['vcruntime140.dll', 'flutter_windows.dll'];
      expect(
        (await inspectBundle(root, plan(), invoke: dump))['eligible'],
        isEmpty,
      );
      final link = Link(p.join(root.path, 'redirect.exe'))
        ..createSync(app.path);
      await expectLater(
        inspectBundle(root, {
          ...plan(),
          'executable': p.basename(link.path),
        }, invoke: dump),
        throwsFormatException,
      );
    },
    skip: Platform.isWindows
        ? 'Requires permission to create symbolic links'
        : false,
  );
}
