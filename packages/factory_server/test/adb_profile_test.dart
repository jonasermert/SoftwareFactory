import 'dart:convert';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  final key = List.filled(32, 97);
  for (final (id, qemu, emulator) in [
    ('private-id', '0', false),
    ('private-id', '1', true),
    ('emulator-5554', '0', true),
  ]) {
    test(
      'read only the selected ADB device and keep its identity private ($id, $qemu)',
      () async {
        final commands = <List<String>>[];
        final profile = await approvedAdbProfile(
          id,
          'compact',
          approved: true,
          secret: key,
          probe: (args) async {
            commands.add(args);
            return ['device\n', '15\n', qemu][commands.length - 1];
          },
        );
        expect(commands, [
          ['-s', id, 'get-state'],
          ['-s', id, 'shell', 'getprop', 'ro.build.version.release'],
          ['-s', id, 'shell', 'getprop', 'ro.kernel.qemu'],
        ]);
        expect(jsonEncode(profile), isNot(contains(id)));
        expect(profile['kind'], emulator ? 'Android-Emulator' : 'Android');
        expect(profile['system'], '15');
        expect(profile['online'], true);
        expect(profile['authorized'], true);
        expect((profile['tests'] as List).contains('performance'), !emulator);
        expect(profile['alias'], hasLength(24));
      },
    );
  }
  test('require explicit approval, valid serial, screen and private key before reading', () async {
    for (final (id, screen, approved, size) in [
      ('private-id', 'medium', false, 32),
      ('--help', 'compact', true, 32),
      ('a b', 'compact', true, 32),
      ('host:5555', 'unknown', true, 32),
      ('private-id', 'compact', true, 31),
    ]) {
      await expectLater(
        approvedAdbProfile(
          id,
          screen,
          approved: approved,
          secret: key.take(size).toList(),
          probe: (_) async => fail('Unexpected ADB invocation'),
        ),
        throwsA(isA<Denied>()),
      );
    }
  });
  test('stop after an unavailable or unauthorized response', () async {
    var calls = 0;
    await expectLater(
      approvedAdbProfile(
        'private-id',
        'wide',
        approved: true,
        secret: key,
        probe: (_) async {
          calls++;
          return 'unauthorized';
        },
      ),
      throwsA(isA<Denied>()),
    );
    expect(calls, 1);
  });
}
