part of '../../factory_server.dart';

/// Look for an existing profile before creating a new one. Trial builds use
/// their own names so a checkout containing real data is never auto-upgraded.
Directory portableState(
  Directory home,
  Directory cwd,
  Map<String, String> env, {
  String? selected,
  bool trial = true,
}) {
  Directory expand(String path) {
    if (path == '~') return home;
    if (path.startsWith('~/')) path = p.join(home.path, path.substring(2));
    return Directory(p.normalize(p.absolute(path)));
  }

  selected ??= env['FACTORY_STATE'];
  if (selected != null && selected.isNotEmpty) return expand(selected);
  final suffix = trial ? '-dart' : '';
  final paths = <String>{};
  for (final dir in [
    if ((env['FACTORY_ROOT'] ?? '').isNotEmpty) expand(env['FACTORY_ROOT']!),
    cwd,
    Directory(p.join(home.path, 'IdeaProjects', 'softwarefactory')),
    Directory(p.join(home.path, 'IdeaProjects', 'SoftwareFactory')),
    Directory(p.join(home.path, 'softwarefactory')),
  ]) {
    if (File(p.join(dir.path, 'config', 'projects.yaml')).existsSync() &&
        (File(p.join(dir.path, 'scripts', 'dashboard.py')).existsSync() ||
            File(
              p.join(
                dir.path,
                'packages',
                'factory_server',
                'bin',
                'factory_server.dart',
              ),
            ).existsSync())) {
      paths.add(p.join(dir.resolveSymbolicLinksSync(), '.factory$suffix'));
    }
  }
  paths.add(p.join(home.path, '.softwarefactory$suffix'));
  final existing = paths
      .where((path) => File(p.join(path, 'board.sqlite3')).existsSync())
      .toList();
  if (existing.length > 1) {
    throw FormatException(
      'Multiple databases found. Select --state PATH.\n${existing.join('\n')}',
    );
  }
  return Directory(existing.firstOrNull ?? paths.first);
}

Future<void> portableAccount(
  Access access, {
  required String Function(String) secret,
  required void Function(String) show,
}) async {
  final accounts = {
    for (final row in await access.db.rows('SELECT name,role FROM accounts'))
      row['name']: row['role'],
  };
  if (accounts.isEmpty) {
    show('First start · Administrator admin');
    while (true) {
      final pass = secret('New password (15–256 characters): ');
      if (pass.runes.length < 15 || pass.runes.length > 256) {
        show('Enter a password with 15 to 256 characters.');
      } else if (pass != secret('Repeat the password: ')) {
        show('Passwords do not match.');
      } else {
        await access.bootstrap('admin', pass);
        return;
      }
    }
  }
}

String? tunnelHint(int port, String login, String host) {
  final valid = RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$');
  if (port < 1 ||
      port > 65535 ||
      !valid.hasMatch(login) ||
      !valid.hasMatch(host))
    return null;
  return 'ssh -NT -o ExitOnForwardFailure=yes -L 127.0.0.1:$port:127.0.0.1:$port $login@$host';
}

Future<void> _connectionHint(int port) async {
  if (Platform.isWindows) return;
  try {
    final login = await Process.run('/usr/bin/id', [
      '-un',
    ]).timeout(const Duration(seconds: 3));
    if (login.exitCode != 0) return;
    var host = Platform.localHostname;
    if (Platform.isMacOS) {
      final local = await Process.run('/usr/sbin/scutil', [
        '--get',
        'LocalHostName',
      ]).timeout(const Duration(seconds: 3));
      if (local.exitCode == 0) host = '${local.stdout.toString().trim()}.local';
    }
    final hint = tunnelHint(port, login.stdout.toString().trim(), host);
    if (hint != null)
      stdout.writeln('From a second computer with SSH access:\n$hint');
  } on Exception {
    // The local server works even if no SSH host can be identified.
  }
}

class PortableLaunch {
  PortableLaunch._(this.state, this.port, this.offline, this.noBrowser);
  final Directory state;
  final int port;
  final bool offline, noBrowser;

  static final parser = ArgParser(allowTrailingOptions: false)
    ..addOption('state', help: 'Folder with board.sqlite3')
    ..addOption('port', defaultsTo: '8765')
    ..addFlag(
      'ephemeral',
      negatable: false,
      help: 'Choose a free loopback port',
    )
    ..addFlag('offline', negatable: false, help: 'Skip pilot refresh')
    ..addFlag('no-browser', negatable: false, help: 'Do not open a browser')
    ..addFlag('help', abbr: 'h', negatable: false);
  factory PortableLaunch.parse(List<String> args) {
    final options = parser.parse(args);
    final port = int.tryParse(options['port'] as String);
    final ephemeral = options.flag('ephemeral');
    if (options.rest.isNotEmpty ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        (ephemeral && options.wasParsed('port')) ||
        options['state'] == '') {
      throw const FormatException('Invalid arguments');
    }
    final env = Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'];
    if (home == null || !p.isAbsolute(home))
      throw const FormatException('Home directory missing');
    return PortableLaunch._(
      portableState(
        Directory(home),
        Directory.current,
        env,
        selected: options['state'],
      ),
      ephemeral ? 0 : port,
      options['offline'],
      options['no-browser'],
    );
  }

  File manifest(Directory root) {
    final dir = Directory(p.join(state.path, 'pilot'));
    if (FileSystemEntity.isLinkSync(dir.path))
      throw const FormatException('Linked pilot folder');
    dir.createSync();
    _protect(dir.path, 0x1c0);
    final plan = File(p.join(dir.path, 'plan.yaml'));
    if (FileSystemEntity.isLinkSync(plan.path))
      throw const FormatException('Linked pilot plan');
    if (!plan.existsSync()) {
      final data = File(p.join(root.path, 'campaigns', 'regression-pilot.yaml'))
          .readAsBytesSync();
      plan.createSync(exclusive: true);
      plan.writeAsBytesSync(data, flush: true);
      _protect(plan.path, 0x180);
    }
    return plan;
  }

  Future<void> welcome(Dashboard app, File plan, int boundPort) async {
    final url = 'http://127.0.0.1:$boundPort/';
    stdout.writeln('Software Factory · $url · Quit with Ctrl+C');
    await _connectionHint(boundPort);
    if (!noBrowser) {
      try {
        await Process.start(Platform.isMacOS ? '/usr/bin/open' : 'xdg-open', [
          url,
        ], mode: ProcessStartMode.detached);
      } on ProcessException {
        stderr.writeln('Open $url in a browser.');
      }
    }
    // The pilot plan names projects of the bundled catalog.
    if (offline || app.signIn != null) return;
    try {
      final gh = await Process.start(
        'gh',
        ['auth', 'status', '--hostname', 'github.com'],
        environment: {'GH_PROMPT_DISABLED': '1'},
      );
      await gh.stdin.close();
      final drains = Future.wait([
        gh.stdout.drain<void>(),
        gh.stderr.drain<void>(),
      ]);
      final code = await gh.exitCode.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          gh.kill(ProcessSignal.sigkill);
          return 1;
        },
      );
      await drains;
      if (code != 0) throw const FormatException();
      await Pilot(app).refresh(plan);
      stdout.writeln('Pilot refresh complete.');
    } on Exception {
      stderr.writeln('Pilots offline. Check gh auth login and the pilot plan.');
    }
  }
}
