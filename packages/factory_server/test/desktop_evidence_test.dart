import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_reports/factory_reports.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  File file(String name) => File(p.join(root.path, name));
  setUp(() {
    root = Directory(
      Directory.systemTemp
          .createTempSync('desktop checks ')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.deleteSync(recursive: true));
  });

  test('Wayland wins over XWayland and a display alone cannot establish the session', () {
    expect(
      desktopProfile({
        'XDG_SESSION_TYPE': 'Wayland',
        'WAYLAND_DISPLAY': 'socket',
        'DISPLAY': ':1',
      }, 'Linux'),
      'wayland',
    );
    expect(
      desktopProfile({'XDG_SESSION_TYPE': 'X11', 'DISPLAY': ':1'}, 'Linux'),
      'x11',
    );
    expect(desktopProfile({}, 'Darwin'), 'macos');
    expect(
      () => desktopProfile({'DISPLAY': ':1'}, 'Linux'),
      throwsFormatException,
    );
    expect(
      () => desktopProfile({
        'XDG_SESSION_TYPE': 'wayland',
        'DISPLAY': ':1',
      }, 'Linux'),
      throwsFormatException,
    );
    expect(() => desktopProfile({}, 'Windows'), throwsFormatException);
  });

  final head = 'b' * 40;
  test('compare cancellation and focus without revealing file names or input fields', () async {
    final fixture = file('Greetings from Köln.txt')..writeAsStringSync('test');
    final digest = sha256.convert(fixture.readAsBytesSync()).toString();
    RowData capture(String kind, bool focus) => desktopObservation(
      profile: kind,
      name: p.basename(fixture.path),
      original: digest,
      current: sha256.convert(fixture.readAsBytesSync()).toString(),
      plan: {
        'commit': head,
        'focus': focus,
        'unicodeDrop': true,
        'droppedName': 'Greetings from Ko\u0308ln.txt',
        'note': 'private',
      },
    );
    final a = capture('wayland', true);
    expect(a['checks']['unicodeDrop'], isTrue);
    expect(jsonEncode(a), isNot(contains('Greetings')));
    expect(jsonEncode(a), isNot(contains('private')));
    fixture.writeAsStringSync('changed');
    final b = capture('x11', false);
    final one = file('a.json')..writeAsStringSync(jsonEncode(a));
    final two = file('b.json')..writeAsStringSync(jsonEncode(b));
    final report = await desktopObservations(['compare', one.path, two.path]);
    expect(report['missing'], ['macos']);
    expect(report['differ'], ['focus', 'cancelUnchanged']);
    expect(report['table']['focus'], {
      'wayland': true,
      'x11': false,
      'macos': null,
    });
    expect(report['table']['portal']['x11'], isNull);
    expect(report['release'], isNull);
    for (final changed in [
      a,
      {...b, 'fixture': 'c' * 64},
      {...b, 'commit': 'a' * 40},
      {...b, 'desktop': 'windows'},
    ]) {
      expect(
        () => compareDesktopObservations([a, changed]),
        throwsFormatException,
      );
    }
    expect(() => compareDesktopObservations([]), throwsFormatException);
  });

  test('ASCII names and changed observed names cannot pass a Unicode drop', () {
    for (final name in ['file', 'Grüße']) {
      final report = desktopObservation(
        profile: 'macos',
        name: name,
        original: 'a' * 64,
        current: 'a' * 64,
        plan: {'commit': head, 'droppedName': 'file', 'unicodeDrop': true},
      );
      expect(report['checks']['unicodeDrop'], isFalse);
    }
    expect(
      () => desktopObservation(
        profile: 'macos',
        name: 'file',
        original: 'a' * 64,
        current: 'a' * 64,
        plan: {'commit': head, 'focus': 'true'},
      ),
      throwsA(isA<TypeError>()),
    );
  });

  test('XML and binary entitlements expose only enabled file permissions and sandbox', () {
    final plist = file('rights.plist');
    const key = 'com.apple.security.files.user-selected.read-only';
    const expected = {
      'sandbox': true,
      'fileAccess': [key],
    };
    plist.writeAsStringSync(
      '<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/>'
      '<key>$key</key><true/><key>com.apple.security.files.downloads.read-write</key><false/>'
      '<key>private</key><string>hidden</string></dict></plist>',
    );
    expect(desktopEntitlements(plist), expected);
    plist.writeAsBytesSync(
      base64Decode(
        'YnBsaXN0MDDTAQIDBAUEXxAeY29tLmFwcGxlLnNlY3VyaXR5LmFwcC1zYW5kYm94XxAtY29tLmFwcGxlLnNlY3VyaXR5LmZpbGVzLmRvd25sb2Fkcy5yZWFkLXdyaXRlXxAwY29tLmFwcGxlLnNlY3VyaXR5LmZpbGVzLnVzZXItc2VsZWN0ZWQucmVhZC1vbmx5CQgIDzBgk5QAAAAAAAABAQAAAAAAAAAGAAAAAAAAAAAAAAAAAAAAlQ==',
      ),
    );
    expect(desktopEntitlements(plist), expected);
    plist.writeAsStringSync('<plist><array/></plist>');
    expect(() => desktopEntitlements(plist), throwsA(isA<Denied>()));
  });

  if (Platform.isLinux) {
    test(
      'quoted Exec path, system and local ELF dependencies, no execution',
      () async {
        final executable = file('test app');
        final entry = file('app.desktop');
        file('a.c').writeAsStringSync(
          '#include <stdio.h>\nint main(void){puts("test");return 0;}',
        );
        final compiled = await Process.run('cc', [
          'a.c',
          '-o',
          executable.path,
        ], workingDirectory: root.path);
        expect(compiled.exitCode, 0, reason: compiled.stderr.toString());
        Future<RowData> inspect(
          String command, [
          Set<String>? libraries,
        ]) async {
          entry.writeAsStringSync(
            '[Desktop Entry]\nType=Application\nExec=$command\n',
          );
          return inspectLinuxDesktop(
            root,
            'test app',
            entry,
            system: libraries,
          );
        }

        final command = '"${executable.path}" %U';
        final first = await inspect(command, {});
        expect(first['missing'], isNotEmpty);
        expect(first['passed'], false);
        final known = (first['missing'] as List).cast<String>().toSet();
        expect((await inspect(command, known))['passed'], true);
        expect((await inspect(command))['passed'], true);
        expect((await inspect('/other', known))['execMatches'], false);
        await expectLater(
          inspect('"unterminated', known),
          throwsA(isA<Denied>()),
        );
        final lib = Directory(p.join(root.path, 'lib'))..createSync();
        executable.copySync(p.join(lib.path, 'libsample.so.1'));
        expect(
          (await inspect(command, known))['needed'],
          contains('lib/libsample.so.1'),
        );
        Link(p.join(lib.path, 'outside.so')).createSync('/bin/sh');
        await expectLater(inspect(command, known), throwsA(isA<Denied>()));
        await expectLater(
          inspectLinuxDesktop(root, '/bin/sh', entry, system: known),
          throwsA(isA<Denied>()),
        );
      },
    );
  }
}
