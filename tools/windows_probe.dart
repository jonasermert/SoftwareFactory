import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:factory_core/orders.dart' show orderHash;
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart' as win;

import 'desktop_recovery.dart' show closedProfileDigest, verifiedManualSnapshot;

void _check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

/// Return only the visible window owned by the process we just launched.
win.HWND? _window(int pid) => using((arena) {
  final title = win.PCWSTR('Software Factory'.toNativeUtf16(allocator: arena));
  final owner = arena<ffi.Uint32>();
  win.HWND? previous;
  while (true) {
    final window = win.FindWindowEx(null, previous, null, title).value;
    if (window.address == 0) return null;
    win.GetWindowThreadProcessId(window, owner);
    if (owner.value == pid && win.IsWindowVisible(window)) return window;
    previous = window;
  }
});

Future<void> checkWindow(Directory stage) async {
  if (!Platform.isWindows) throw UnsupportedError('Native Windows required');
  final profile = await Directory.systemTemp.createTemp('factory-window-');
  try {
    final app = await Process.start(
      p.join(stage.path, 'SoftwareFactory.exe'),
      const [],
      workingDirectory: stage.path,
      environment: {
        'FACTORY_LOCAL_SIGN_IN': '1',
        'FACTORY_STATE': profile.path,
      },
    );
    unawaited(app.stdout.drain<void>());
    unawaited(app.stderr.drain<void>());
    int? code;
    final exit = app.exitCode.then((value) => code = value);
    try {
      final clock = Stopwatch()..start();
      final board = File(p.join(profile.path, 'board.sqlite3'));
      while (clock.elapsed < const Duration(seconds: 40)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        _check(code == null, 'Desktop exited before its first frame');
        final handle = _window(app.pid);
        if (handle == null || !board.existsSync()) continue;
        final closed = win.PostMessage(
          handle,
          win.WM_CLOSE,
          const win.WPARAM(0),
          const win.LPARAM(0),
        );
        _check(
          closed.value && await exit.timeout(const Duration(seconds: 10)) == 0,
          'Desktop did not close normally',
        );
        return;
      }
      throw TimeoutException('Dashboard window or temporary database missing');
    } finally {
      if (code == null) {
        try {
          await Process.run('taskkill.exe', [
            '/PID',
            '${app.pid}',
            '/T',
            '/F',
          ]).timeout(const Duration(seconds: 8));
        } finally {
          app.kill();
          await exit;
        }
      }
    }
  } finally {
    for (int i = 0; i < 20 && profile.existsSync(); i++) {
      try {
        await profile.delete(recursive: true);
      } on FileSystemException {
        if (i == 19) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }
}

/// Check the nine replies without logging their potentially private contents.
int verifyEngineReplies(
  List<dynamic> replies, {
  required int code,
  required bool first,
  String? expectedCard,
}) {
  const statuses = [401, 200, 200, 200, 200, 200, 200, 200, 401];
  _check(
    code == 0 && replies.length == statuses.length,
    'Unexpected session sequence (exit $code)',
  );
  for (final (index, status) in statuses.indexed) {
    final row = replies[index];
    _check(
      row is Map && row['status'] == status,
      'Unexpected session sequence at reply $index',
    );
  }
  final snapshot = replies[2]['body'], storage = replies[6]['body'];
  final updates = replies[4]['body'], checks = replies[5]['body'];
  _check(
    updates is Map &&
        updates['installed'] is String &&
        updates['installed'].isNotEmpty == true,
    'Missing desktop version',
  );
  _check(
    checks is Map &&
        checks['history'] is List &&
        checks['history'].isEmpty == true,
    'Unexpected Flutter check history',
  );
  _check(snapshot is Map && snapshot['tasks'] is List, 'Missing task list');
  final before = snapshot['tasks'] as List;
  final saved = replies[3]['body'];
  _check(
    saved is Map && saved['tasks'] is List && saved['tasks'].length == 1,
    'Expected one setup task',
  );
  final card = saved['tasks'].single;
  _check(
    card is Map<String, dynamic> &&
        card['title'] == 'Setup-Probe' &&
        card['project'] == 'demobooks' &&
        card['revision'] == 1 &&
        card['id'] is int &&
        card['id'] > 0 &&
        card['events'] is List &&
        card['events'].length == 1 &&
        card['events'].single is Map &&
        card['events'].single['kind'] == 'created',
    'Invalid setup task or history',
  );
  _check(
    first
        ? before.isEmpty
        : before.length == 1 &&
              before.single is Map<String, dynamic> &&
              orderHash(before.single) == expectedCard &&
              orderHash(card) == expectedCard,
    'Unexpected task data across reinstall',
  );
  _check(
    storage is Map &&
        storage['integrity'] == true &&
        storage['backups'] is List &&
        (storage['backups'] as List).any(
          (b) =>
              b is Map &&
              b['file'] is String &&
              b['file'].startsWith('manual-') == true,
        ),
    'Database or backup missing',
  );
  _check(
    snapshot is Map && snapshot['projects'] is List,
    'Project catalog missing',
  );
  final projects = {
    for (final row in snapshot['projects'])
      if (row is Map) row['key'],
  };
  _check(
    projects.containsAll(['demomeals', 'demobooks', 'demonested']),
    'Project catalog missing',
  );
  return projects.length;
}

Future<String> _profileInventory(Directory profile) async {
  final database = await closedProfileDigest(profile);
  final entries =
      await profile.list(recursive: true, followLinks: false).toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final inventory = <String, String?>{};
  for (final entry in entries) {
    final name = p.relative(entry.path, from: profile.path);
    if (entry is File) {
      inventory[name] = (await sha256.bind(entry.openRead()).first).toString();
    } else if (entry is Directory) {
      inventory[name] = null;
    } else {
      throw StateError('Unexpected linked entry in the trial profile');
    }
  }
  _check(
    await closedProfileDigest(profile) == database,
    'Profile changed during inventory',
  );
  return jsonEncode(inventory);
}

Future<void> _preserveProfile(
  Directory profile,
  String action,
  Future<void> Function() perform,
) async {
  final before = await _profileInventory(profile);
  await perform();
  _check(
    await _profileInventory(profile) == before,
    '$action changed the profile',
  );
}

Future<void> verifyUninstall(
  Directory profile,
  Map inventory,
  (String, String) backup,
  Future<void> Function() uninstall,
) async {
  _check(
    await verifiedManualSnapshot(profile, inventory, {}) == backup,
    'Invalid manual backup before uninstall',
  );
  await _preserveProfile(profile, 'Uninstall', uninstall);
  _check(
    await verifiedManualSnapshot(profile, inventory, {}) == backup,
    'Uninstall changed the manual backup',
  );
}

/// Exercise the same temporary installation before and after a reinstall.
/// No credentials are placed on a command line or recorded in the output.
Future<void> verifyEngine(
  File executable, {
  bool trial = false,
  Future<void> Function()? reinstall,
  Future<void> Function()? uninstall,
}) async {
  final random = Random.secure();
  final password = base64Url.encode(
    List.generate(24, (_) => random.nextInt(256)),
  );
  final state = await Directory.systemTemp.createTemp('factory-engine-');
  try {
    late String expectedCard;
    late (String, String) backup;
    late Map inventory;
    for (final first in [true, false]) {
      if (!first && reinstall != null) {
        await _preserveProfile(state, 'Reinstall', reinstall);
      }
      final requests = <(String, Map<String, dynamic>)>[
        ('snapshot', {}),
        (first ? 'setup' : 'login', {'name': 'admin', 'password': password}),
        ('snapshot', {}),
        if (first)
          ('tasks', {'project': 'demobooks', 'title': 'Setup-Probe'})
        else
          ('snapshot', {}),
        ('updates', {'action': 'version'}),
        ('checks', {'action': 'status', 'key': 'demonested'}),
        ('storage', {'action': first ? 'backup' : 'status'}),
        ('account', {'action': 'logout'}),
        ('snapshot', {}),
      ];
      final engine = await Process.start(
        executable.absolute.path,
        [if (trial) 'desktop'],
        workingDirectory: state.path,
        environment: {
          'FACTORY_LOCAL_SIGN_IN': '1',
          'FACTORY_STATE': state.path,
          if (trial) 'FACTORY_ROOT': executable.absolute.parent.parent.path,
        },
      );
      final lines = engine.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .toList();
      final errors = engine.stderr.drain<void>();
      try {
        for (final (route, data) in requests) {
          engine.stdin.writeln(
            jsonEncode({'path': route, 'body': jsonEncode(data)}),
          );
        }
        await engine.stdin.close();
        final (code, _, raw) = await (
          engine.exitCode,
          errors,
          lines,
        ).wait.timeout(Duration(seconds: trial ? 45 : 40));
        final replies = raw.map(jsonDecode).toList();
        final count = verifyEngineReplies(
          replies,
          code: code,
          first: first,
          expectedCard: first ? null : expectedCard,
        );
        inventory = replies[6]['body'];
        final current = await verifiedManualSnapshot(state, inventory, {});
        if (first) {
          expectedCard = orderHash(replies[3]['body']['tasks'].single);
          backup = current;
        } else {
          _check(current == backup, 'Reinstall changed the manual backup');
        }
        stdout.writeln('Engine OK, $count projects');
      } finally {
        engine.kill();
        await engine.exitCode;
      }
    }
    if (uninstall != null) {
      await verifyUninstall(state, inventory, backup, uninstall);
    }
  } finally {
    await state.delete(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  if (args.length != 2 || !['legacy', 'trial'].contains(args.first)) {
    throw const FormatException('legacy|trial ENGINE');
  }
  await verifyEngine(File(args.last), trial: args.first == 'trial');
}
