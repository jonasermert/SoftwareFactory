part of '../../factory_server.dart';

typedef _Owner = (int, String);
typedef _Binary = (String, String);

class _CliJob {
  _CliJob(this.owner, this.project, this.args, this.binary, this.preview);
  final _Owner owner;
  final String project;
  final List<String> args;
  final _Binary binary;
  final _CliPreview? preview;
  final id = _identifier(), stop = Cancellation(), clock = Stopwatch()..start();
  late Future<void> worker;
  String state = 'running', output = '';
  Duration? finished;
  int? code;
  int revision = 0;
  bool truncated = false;

  void append(String text) {
    revision++;
    output += text;
    if (output.length > 32768) {
      truncated = true;
      final start = output.length - 32768;
      final unit = output.codeUnitAt(start);
      output = output.substring(
        start + (unit >= 0xdc00 && unit <= 0xdfff ? 1 : 0),
      );
    }
  }

  RowData result() => {
    'id': id,
    'project': project,
    'command': 'cli ${args.join(" ")}',
    'schema': cliSchema,
    'revision': revision,
    'cliVersion': args.first == '--version' && state == 'passed' && !truncated
        ? cliVersion(output)
        : null,
    'hint': cliHint(state, code),
    ...describeCli(args),
    'state': state,
    'output': output,
    'code': code,
    'truncated': truncated,
    'elapsed': ((finished ?? clock.elapsed).inMilliseconds / 100).round() / 10,
    'confirm': preview != null && state == 'preview',
  };

  Future<void> run(
    Directory root,
    Map<String, String> env,
    BoardStore db,
  ) async {
    Directory? stage;
    var outcome = 'failed';
    final out = CliOutput(append), err = CliOutput(append);
    try {
      if (preview != null) {
        stage = Directory.systemTemp.createTempSync('factory-cli-');
        File(p.join(root.path, 'pubspec.yaml'))
            .copySync(p.join(stage.path, 'pubspec.yaml'));
      }
      final runner = LocalProcesses(
        (text, {required isError}) => (isError ? err : out).add(text),
        environment: _toolEnvironment(env),
        inherit: false,
      );
      code = await runner.run(
        Command('.', [binary.$1, ...args]),
        stage ?? root,
        const Duration(minutes: 10) - clock.elapsed,
        stop,
      );
      out.finish();
      err.finish();
      if (code == 0) {
        final notes = args.take(3).join(' ') == _notesCommand;
        if (preview != null) {
          append(preview!.collect(stage!, includeNotes: notes));
        } else if (notes) {
          append(
            '\nFactory proposal · requires package:test as a dev dependency\n',
          );
          for (final file in _notesFiles.entries) {
            append('+ ${file.key}\n${file.value}\n');
          }
        }
        outcome = preview == null ? 'passed' : 'preview';
      }
    } on Cancelled {
      outcome = 'cancelled';
    } on TimeoutException {
      outcome = 'timeout';
    } on Denied catch (e) {
      append('\n${e.reason}');
    } catch (_) {
      append('\nCli could not complete the order.');
    } finally {
      try {
        stage?.deleteSync(recursive: true);
      } on FileSystemException {
        append('\nTemporary directory could not be removed.');
      }
      finished = clock.elapsed;
      state = outcome;
      revision++;
      try {
        await db.audit(
          owner.$2,
          'cli.finish',
          '$project/$id/$state/${code ?? "None"}',
        );
      } catch (_) {
        append('\nConclusion could not be saved in the audit log.');
      }
    }
  }
}

class ProjectTerminal {
  ProjectTerminal(this.app, {Map<String, String>? environment})
    : policy = CliPolicy(environment);
  final Dashboard app;
  final CliPolicy policy;
  final _jobs = <String, _CliJob>{};
  bool _closed = false;
  Timer? _timer;
  Future<void> _tail = Future.value();
  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _tail.then((_) => work());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<_Binary?> _binary() async {
    final path = policy.env['FACTORY_CLI'] ?? '';
    bool valid(String path) {
      final ext = p.extension(path).toLowerCase();
      return p.isAbsolute(path) &&
          !['.cmd', '.bat', '.ps1'].contains(ext) &&
          (!Platform.isWindows || ext == '.exe');
    }

    if (!valid(path)) return null;
    try {
      final file = File(File(path).resolveSymbolicLinksSync());
      if (!valid(file.path) ||
          !file.existsSync() ||
          !Platform.isWindows && (file.statSync().mode & 0x49) == 0)
        return null;
      final expected = policy.env['FACTORY_CLI_SHA256'];
      final digest = (await sha256.bind(file.openRead()).first).toString();
      if (expected != null && expected.toLowerCase() != digest) return null;
      return (file.path, digest);
    } on FileSystemException {
      return null;
    }
  }

  Future<bool> _authorized(_Owner owner) async => (await app.db.rows(
    '''SELECT 1 FROM sessions s JOIN accounts a USING(name)
      WHERE s.id=? AND s.name=? AND s.expires>? AND a.enabled=1 AND a.role='admin' ''',
    [owner.$1, owner.$2, app.access.now()],
  )).isNotEmpty;

  Future<void> _sweep({bool all = false}) async {
    for (final job in _jobs.values.toList()) {
      var drop =
          all ||
          job.finished != null &&
              job.clock.elapsed - job.finished! >= const Duration(minutes: 10);
      try {
        drop = drop || !await _authorized(job.owner);
      } catch (_) {
        drop = true;
      }
      if (drop) {
        job.stop.cancel();
        await job.worker;
        _jobs.remove(job.id);
      }
    }
    if (_jobs.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> close() {
    _closed = true;
    return _serial(() => _sweep(all: true));
  }

  Future<(Directory, String)> _location(String key) async {
    final path = app.links()[key];
    final head = await app.checkoutHead(key);
    _validCli(
      path != null && head != null && path == app.links()[key],
      'Check checkout, origin and package.',
    );
    final dir = packageRoot(Directory(path!), app.board.projects[key]!);
    return (Directory(dir.resolveSymbolicLinksSync()), head!);
  }

  Future<List<RowData>> _receipts(String actor, String key) async {
    final result = <RowData>[];
    for (final row in await app.db.rows(
      """SELECT created,target FROM audit WHERE actor=? AND action='cli.finish'
      AND substr(target,1,length(?)+1)=?||'/' ORDER BY id DESC LIMIT 10""",
      [actor, key, key],
    )) {
      final parts = (row['target'] as String).split('/');
      if (parts.length != 4 ||
          parts.first != key ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(parts[1]) ||
          ![
            'passed',
            'failed',
            'cancelled',
            'timeout',
            'preview',
            'applied',
          ].contains(parts[2]) ||
          !RegExp(r'^(None|-?[0-9]{1,10})$').hasMatch(parts[3]))
        continue;
      result.add({
        'project': key,
        'id': parts[1],
        'state': parts[2],
        'code': int.tryParse(parts[3]),
        'at': row['created'],
      });
    }
    return result;
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() current,
  ) => _serial(() async {
    final actor = await current();
    if (_closed || actor['role'] != 'admin') throw const Denied();
    final owner = (actor['sid'] as int, actor['name'] as String);
    final op = data['op'];
    _validCli(['list', 'start', 'poll', 'cancel', 'confirm'].contains(op));
    final key = data['project'] is String ? data['project'] as String : '';
    final projects = app.links().keys.where((k) {
      final profile = app.board.projects[k];
      return profile != null &&
          profile['available'] != false &&
          RegExp('^(flutter|dart)-').hasMatch(profile['type']);
    }).toList()..sort();
    await _sweep();
    Future<void> requireCurrent() async {
      if (_closed || !await _authorized(owner)) throw const Denied();
    }

    await requireCurrent();
    final linked = projects.contains(key);
    if (op == 'list') {
      final binary = await _binary();
      String? head;
      var reason = 'Selecting a checkout.';
      if (linked) {
        try {
          head = (await _location(key)).$2;
          reason = binary == null ? 'FACTORY_CLI check.' : '';
        } on Denied catch (e) {
          reason = e.reason;
        }
      }
      final jobs = _jobs.values.where(
        (job) => linked && job.owner == owner && job.project == key,
      );
      final history = jobs
          .where((j) => j.binary == binary)
          .map((j) => j.result())
          .toList();
      final detected = history.reversed
          .map((r) => r['cliVersion'])
          .whereType<String>()
          .firstOrNull;
      final observed = {
        for (final row in history)
          if (detected != null &&
              ['passed', 'preview', 'applied'].contains(row['state']))
            row['command'] as String,
      }.toList()..sort();
      final commands = policy.commands(key);
      final receipts = linked ? await _receipts(owner.$2, key) : <RowData>[];
      await requireCurrent();
      return {
        'projects': projects,
        'configured': binary != null,
        'receipts': receipts,
        'cliVersion': detected,
        'observed': observed,
        'schema': cliSchema,
        'capabilities': [
          for (final cmd in commands) describeCli(cmd.split(' ')),
        ],
        'commands': [for (final cmd in commands) 'cli $cmd'],
        'jobs': [
          for (final job in jobs.skip(max(0, jobs.length - 10))) job.result(),
        ],
        'readiness': {
          'ready': binary != null && head != null,
          'verified': head != null,
          'commit': head,
          'package': linked
              ? (app.board.projects[key]!['directory'] ?? '.')
              : null,
          'write': linked && policy.write(key),
          'checks': linked && policy.trusted(key),
          'reason': reason,
        },
      };
    }
    _validCli(linked, 'First Link a Working Copy.');
    void requireFree() => _validCli(
      !_jobs.values.any((j) => j.project == key && j.finished == null),
      'In this project, an order is already running.',
    );
    if (op == 'start') {
      final binary = await _binary();
      _validCli(binary != null, 'FACTORY_CLI Put on the compiled CLI.');
      final args = policy.parse(key, data['command']);
      requireFree();
      if (_jobs.length >= 64) {
        final oldest = _jobs.values.firstWhereOrNull(
          (job) => job.finished != null && job.state != 'preview',
        );
        if (oldest != null) {
          await oldest.worker;
          _jobs.remove(oldest.id);
        }
      }
      _validCli(
        _jobs.length < 64,
        'Terminal ausgelastet. Please try again later.',
      );
      final (dir, head) = await _location(key);
      final preview = args.first == 'generate' && args.length == 3
          ? _CliPreview(dir, head)
          : null;
      final job = _CliJob(owner, key, args, binary!, preview);
      _validCli(await _binary() == binary, 'Executable changed.');
      await app.db.write(() async {
        await requireCurrent();
        await app.db.audit(
          owner.$2,
          'cli.start',
          '$key/${job.id}/${args.first}',
        );
      });
      _jobs[job.id] = job;
      job.worker = job.run(dir, policy.env, app.db);
      _timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => _serial(() => _sweep()),
      );
      return job.result();
    }
    _validCli(data['id'] is String);
    final job = _jobs[data['id']];
    if (job == null || job.owner != owner || job.project != key)
      throw const Denied();
    if (op == 'cancel') job.stop.cancel();
    if (op == 'confirm') {
      requireFree();
      final (dir, head) = await _location(key);
      await app.db.write(() async {
        await requireCurrent();
        _validCli(
          policy.write(key) &&
              job.state == 'preview' &&
              job.preview != null &&
              job.clock.elapsed - job.finished! < const Duration(minutes: 5),
          'Preview missing or expired.',
        );
        await app.db.audit(owner.$2, 'cli.apply', '$key/${job.id}');
        job.preview!.apply(dir, head);
        job.state = 'applied';
        job.append('\nFiles taken over. Check changes in the git diff.');
      });
    }
    return job.result();
  });
}

Map<String, String> _toolEnvironment(Map<String, String> env) {
  const keys = {
    'PATH',
    'HOME',
    'USERPROFILE',
    'APPDATA',
    'LOCALAPPDATA',
    'SYSTEMROOT',
    'WINDIR',
    'TEMP',
    'TMP',
    'TMPDIR',
    'LANG',
    'LC_ALL',
    'PUB_CACHE',
    'FLUTTER_ROOT',
    'JAVA_HOME',
    'ANDROID_HOME',
    'ANDROID_SDK_ROOT',
    'COMSPEC',
  };
  return {
    for (final e in env.entries)
      if (keys.contains(e.key.toUpperCase())) e.key: e.value,
    'NO_COLOR': '1',
    'CI': 'true',
    'DART_SUPPRESS_ANALYTICS': 'true',
  };
}
