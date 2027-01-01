part of '../../factory_server.dart';

RowData localDeviceProfile(
  RowData row,
  String screen,
  List<int> key,
  bool authorized, {
  int? observed,
}) {
  final size = _screenName(screen),
      platform = row['targetPlatform'].split('-').first;
  _allowed(['android', 'ios'].contains(platform) && _sizes.contains(size));
  final version = RegExp(r'\d+(?:\.\d+)*').firstMatch(row['sdk']);
  _allowed(version != null && row['id'] is String && row['id'].isNotEmpty);
  final virtual = row['emulator'] == true;
  return {
    'alias': _alias(key, row['id'], 24),
    'kind': platform == 'android'
        ? (virtual ? 'Android-Emulator' : 'Android')
        : (virtual ? 'iOS-Simulator' : 'iOS'),
    'system': version!.group(0),
    'screen': size,
    'tests': [
      'integration',
      'accessibility',
      'golden',
      if (!virtual) 'performance',
    ],
    'online': row['isSupported'] == true,
    'authorized': authorized,
    'observed': observed ?? _epoch().floor(),
  };
}

List<int> _deviceSecret() {
  final home =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  _allowed(home != null && p.isAbsolute(home));
  final file = File(p.join(home!, '.factory-device-key'));
  if (!file.existsSync()) {
    file.createSync(exclusive: true);
    _protect(file.path, 0x180);
    file.writeAsBytesSync(_random(32), flush: true);
  }
  _allowed(!FileSystemEntity.isLinkSync(file.path) && file.lengthSync() == 32);
  return file.readAsBytesSync();
}

const _listDevices = ['devices', '--machine'];
List<String> _integrationArgs(String target, String device) {
  _allowed(
    RegExp(
      r'^integration_test/([\p{L}\p{N}_-]+/)*[\p{L}\p{N}_-]+_test\.dart$',
      unicode: true,
    ).hasMatch(target),
  );
  _allowed(
    RegExp(r'^[a-zA-Z0-9._:-]+$').hasMatch(device) && !device.startsWith('-'),
  );
  return ['test', target, '-d', device];
}

Future<RowData> approvedIntegration(
  Directory checkout,
  RowData job,
  String device, {
  FlutterExecutor? execute,
  Cancellation? cancellation,
}) async {
  final root = Directory(checkout.resolveSymbolicLinksSync());
  final String test = job['test'];
  final pieces = test.split('integration_test/');
  _allowed(
    pieces.length == 2 &&
        RegExp(
          r'^(?:[\p{L}\p{N}_-]+/)*$',
          unicode: true,
        ).hasMatch(pieces.first),
  );
  final args = _integrationArgs('integration_test/${pieces.last}', device);
  final base = Directory(p.join(root.path, p.fromUri(pieces.first)));
  final file = File(p.join(root.path, p.fromUri(test)));
  _allowed(
    p.isWithin(root.path, file.resolveSymbolicLinksSync()) &&
        p.equals(base.resolveSymbolicLinksSync(), base.path) &&
        p.equals(file.resolveSymbolicLinksSync(), file.path),
  );
  _allowed(
    await _inspectGit(root, ['rev-parse', '--verify', 'HEAD^{commit}']) ==
            job['commit'] &&
        (await _inspectGit(root, ['status', '--porcelain'])).isEmpty,
  );
  final tree = await _ReportTree.read(root, job['commit']);
  _allowed(['100644', '100755'].contains(tree.files[test]?['mode']));
  final result = _projectFields(job, ['commit', 'id', 'device', 'test']);
  final stop = cancellation ?? Cancellation();
  try {
    final code = await (execute ?? _runFlutter)(
      base,
      args,
      stop,
      (s, {required isError}) => stderr.write(s),
    );
    result['state'] = code == 0 ? 'passed' : 'failed';
  } on Cancelled {
    result['state'] = 'cancelled';
  } on TimeoutException {
    result['state'] = 'cancelled';
  }
  return result;
}

/// Read only the explicitly selected device, never enumerate other devices
/// or include the source identifier or command output in the profile.
Future<RowData> approvedAdbProfile(
  String serial,
  String screen, {
  required bool approved,
  AdbProbe? probe,
  List<int>? secret,
}) async {
  _allowed(
    approved &&
        RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9.:-]{1,120}$').hasMatch(serial) &&
        _sizes.contains(_screenName(screen)),
  );
  final key = secret ?? _deviceSecret();
  _allowed(key.length == 32);
  Future<String> read(List<String> command) async {
    final args = ['-s', serial, ...command];
    return (await (probe == null
            ? _adbProbe(args, timeout: const Duration(seconds: 10))
            : probe(args)))
        .trim();
  }

  _allowed(await read(['get-state']) == 'device', 'Device unavailable');
  final release = await read(['shell', 'getprop', 'ro.build.version.release']);
  final emulator = await read(['shell', 'getprop', 'ro.kernel.qemu']) == '1';
  return localDeviceProfile(
    {
      'id': serial,
      'sdk': release,
      'targetPlatform': 'android',
      'isSupported': true,
      'emulator': emulator || serial.startsWith('emulator-'),
    },
    screen,
    key,
    true,
  );
}

Future<RowData> deviceCommand(List<String> args) async {
  final stop = Cancellation();
  final interrupt = ProcessSignal.sigint.watch().listen((_) => stop.cancel());
  try {
    if (args.firstOrNull == 'adb-profile') {
      final options =
          (ArgParser()
                ..addOption('approved-test-device', mandatory: true)
                ..addOption('screen', mandatory: true))
              .parse(args.skip(1));
      _allowed(options.rest.isEmpty);
      return await approvedAdbProfile(
        options.option('approved-test-device')!,
        options.option('screen')!,
        approved: true,
      );
    }
    if (args.firstOrNull == 'profile') {
      _allowed(
        args.length == 3 || args.length == 4 && args.last == '--authorized',
      );
      final index = int.parse(args[1]);
      _allowed(index >= 0 && _sizes.contains(_screenName(args[2])));
      final out = StringBuffer();
      final timer = Timer(const Duration(seconds: 45), stop.cancel);
      try {
        final code = await _runFlutter(Directory.current, _listDevices, stop, (
          s, {
          required isError,
        }) {
          if (!isError) out.write(s);
        });
        _allowed(code == 0);
        final rows = jsonDecode(out.toString()) as List;
        _allowed(index < rows.length);
        return localDeviceProfile(
          rows[index],
          args[2],
          _deviceSecret(),
          args.length == 4,
        );
      } finally {
        timer.cancel();
      }
    }
    _allowed(
      args.length == 5 &&
          args.first == 'run' &&
          args[3] == '--approved-isolated-test-device',
    );
    return await approvedIntegration(
      Directory(args[2]),
      jsonDecode(File(args[1]).readAsStringSync()),
      args[4],
      cancellation: stop,
    );
  } finally {
    await interrupt.cancel();
  }
}
