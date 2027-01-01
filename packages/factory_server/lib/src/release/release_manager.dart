part of '../../factory_server.dart';

const _releaseActions = {
  'releaseList',
  'releasePlan',
  'releaseVersion',
  'releaseBuild',
  'releaseCancel',
  'releaseStatus',
  'releasePublish',
};

class ReleaseManager {
  ReleaseManager(this.app, {FlutterExecutor? execute, this.provider})
    : _execute = execute ?? _runFlutter;
  final Dashboard app;
  final FlutterExecutor _execute;
  final ReleaseTransport? provider;
  Directory get root =>
      Directory(p.join(app.index.state.path, 'release-builds'));
  Future<void>? running;
  bool _closed = false, _locked = false;
  bool get busy => _locked || running != null;
  Cancellation _stop = Cancellation();
  Object? _owner;
  RowData job = {};
  Future<void> close() async {
    _closed = true;
    _stop.cancel();
    await running;
  }

  Directory _dir(String id) {
    _ensure(
      _buildId.hasMatch(id) && !FileSystemEntity.isLinkSync(root.path),
      'artifact',
    );
    final dir = Directory(p.join(root.path, id));
    _ensure(!FileSystemEntity.isLinkSync(dir.path), 'artifact');
    return dir;
  }

  RowData _readRecord(Directory directory) {
    final metadata = File(p.join(directory.path, 'record.json'));
    _ensure(
      !FileSystemEntity.isLinkSync(metadata.path) &&
          metadata.lengthSync() <= 65536,
      'artifact',
    );
    final saved = jsonDecode(metadata.readAsStringSync()) as RowData;
    _ensure(saved['id'] == p.basename(directory.path), 'artifact');
    return saved;
  }

  List<RowData> history(String key) {
    if (!root.existsSync() || FileSystemEntity.isLinkSync(root.path)) return [];
    final list = <(DateTime, RowData)>[];
    for (final dir
        in root.listSync(followLinks: false).whereType<Directory>()) {
      if (!_buildId.hasMatch(p.basename(dir.path))) continue;
      try {
        final saved = _readRecord(dir);
        if (saved['key'] == key)
          list.add((
            File(p.join(dir.path, 'record.json')).lastModifiedSync(),
            saved,
          ));
      } catch (_) {
        continue;
      }
    }
    list.sort((a, b) => b.$1.compareTo(a.$1));
    return list.take(15).map((v) => v.$2).toList();
  }

  Future<File> artifact(String id, RowData actor) async {
    if (actor['role'] != 'admin') throw const Denied();
    return _checkedFile(id);
  }

  Future<File> _checkedFile(String id) async {
    if (!_buildId.hasMatch(id)) throw const Denied();
    final dir = _dir(id), saved = _readRecord(dir);
    final name = saved['file'];
    if (!app.links().containsKey(saved['key']) ||
        name is! String ||
        !_assetName.hasMatch(name) ||
        !name.startsWith('${saved["key"]}-v'))
      throw const Denied();
    final file = File(p.join(dir.path, name));
    _ensure(await _artifactHash(file) == saved['sha256'], 'artifact');
    return file;
  }

  Future<RowData> _verifiedProof(RowData record) async {
    final file = await _checkedFile(record['id']);
    final source = File(p.join(file.parent.path, 'proof.json'));
    _ensure(
      !FileSystemEntity.isLinkSync(source.path) &&
          source.lengthSync() <= 8000000,
    );
    final proof = jsonDecode(source.readAsStringSync()) as RowData;
    _ensure(proof['checksum'] == record['proof']);
    if (proof['missing'].isEmpty) {
      await verifyArtifact(proof, file, record['head']);
    }
    return proof;
  }

  void _record() {
    final dir = _dir(job['id']);
    if (!dir.existsSync()) return;
    _savePrivate(
      File(p.join(dir.path, 'record.json')),
      _projectFields(job, [
        'id',
        'key',
        'head',
        'tag',
        'target',
        'state',
        'created',
        'file',
        'sha256',
        'size',
        'url',
        'error',
        'draftId',
        'proof',
      ]),
    );
  }

  void _progress(String state, [RowData extra = const {}]) {
    job = {...job, 'state': state, ...extra};
  }

  Future<void> _verify() async {
    _ensure(!_closed && !_stop.cancelled && app.checks.enabled, 'cancelled');
    final current = await releasePlan(app, job['key']);
    _ensure(current['fingerprint'] == job['fingerprint'], 'changed');
    if (job['sha256'] != null) {
      final file = File(p.join(_dir(job['id']).path, job['file']));
      _ensure(await _artifactHash(file) == job['sha256'], 'artifact');
    }
    _ensure(!_stop.cancelled, 'cancelled');
  }

  Future<void> _build() async {
    try {
      final dir = _dir(job['id']);
      await _privateDirectory(root);
      _ensure(!dir.existsSync(), 'artifact');
      await _privateDirectory(dir);
      _record();
      final temp = await Directory.systemTemp.createTemp('factory-release-');
      late File artifact;
      late String digest, name;
      try {
        final work = Directory(temp.resolveSymbolicLinksSync());
        await _stagePackage(Directory(job['directory']), work, _stop);
        for (final path in ['build', '.dart_tool']) {
          _ensure(
            FileSystemEntity.typeSync(
                  p.join(work.path, path),
                  followLinks: false,
                ) ==
                FileSystemEntityType.notFound,
            'generated',
          );
        }
        final target = job['target'] as String,
            offline = job['offline'] as bool;
        final lock = File(p.join(work.path, 'pubspec.lock')).existsSync();
        _ensure(lock || target == 'package', 'lockfile');
        final mode = lock
            ? offline
                  ? 'syncLock'
                  : 'releaseGet'
            : offline
            ? 'packageGetOffline'
            : 'packageGet';
        final commands = {..._modes, ..._releaseTools, 'syncLock': _syncLock};
        for (final step in [
          mode,
          'analyze',
          'coverage',
          if (_targets.containsKey(target)) _targets[target]!,
        ]) {
          _ensure(!_stop.cancelled, 'cancelled');
          _progress(step);
          final coverage = step == 'coverage'
              ? CoverageMeasurement(work)
              : null;
          final code = await _execute(
            work,
            commands[step]!,
            _stop,
            (_, {required isError}) {},
          );
          _ensure(!_stop.cancelled, 'cancelled');
          _ensure(code == 0, 'failed');
          if (coverage != null) job['coverage'] = coverage.measure();
          job['passed'] = [...job['passed'], step];
        }
        _progress('packing');
        final suffix = target == 'apk' ? 'apk' : 'zip';
        name = '${job["key"]}-${job["tag"]}-$target.$suffix';
        _ensure(_assetName.hasMatch(name), 'artifact');
        artifact = File(p.join(dir.path, name));
        await Isolate.run(() => _packRelease(work, target, artifact));
        digest = await _artifactHash(artifact);
        final proof = await buildArtifactProof(job, work, name, digest);
        _savePrivate(File(p.join(dir.path, 'proof.json')), proof);
        job['proof'] = proof['checksum'];
      } finally {
        await temp.delete(recursive: true);
      }
      await _verify();
      _progress('ready', {
        'file': name,
        'size': artifact.lengthSync(),
        'sha256': digest,
        'path': app.desktopMode ? artifact.path : null,
      });
    } catch (error) {
      _progress('failed', {
        'step': job['state'],
        'error': _failure(error, 'build'),
      });
    } finally {
      _saveResult();
    }
  }

  String _failure(Object error, String fallback) => switch (error) {
    CheckFailure() => error.code,
    Cancelled() => 'cancelled',
    TimeoutException() => 'timeout',
    Denied() => 'session',
    _ => fallback,
  };
  void _saveResult() {
    try {
      _record();
    } catch (_) {
      if (job['state'] != 'published')
        _progress('failed', {'error': 'storage'});
    }
  }

  Future<void> _publish(String notes, Future<void> Function() authorize) async {
    try {
      Future<void> verify() async {
        await _verify();
        await authorize();
      }

      await verify();
      _ensure(app.desktopMode || app.github.enabled(job['key']), 'notEnabled');
      final file = File(p.join(_dir(job['id']).path, job['file']));
      final url = await publishRelease(
        provider ?? GitHubReleaseTransport(),
        job,
        file,
        notes,
        _progress,
        verify,
      );
      _progress('published', {'url': url});
    } catch (error) {
      _progress('publishFailed', {
        'step': job['state'],
        'error': _failure(error, 'network'),
      });
    } finally {
      _saveResult();
    }
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final actor = await identity(), sid = actor['sid'];
    if (_closed || actor['role'] != 'admin' || sid == null)
      throw const Denied();
    Future<void> authorize() async {
      final current = await identity();
      if (_closed || current['role'] != 'admin' || current['sid'] != sid)
        throw const Denied();
    }

    final action = data['action'], links = app.links();
    if (action == 'releaseList') {
      return {
        'projects': [
          for (final e in app.board.projects.entries)
            if (links.containsKey(e.key) &&
                e.value['type'].startsWith('flutter-'))
              {'key': e.key, 'repository': e.value['repository']},
        ],
        'tools': app.checks.enabled,
        'active': sid == _owner ? job['key'] : null,
      };
    }
    final key = data['key'];
    _ensure(key is String && links.containsKey(key), 'missing');
    if (action == 'releasePlan') {
      final result = <String, dynamic>{'history': history(key)};
      try {
        result['plan'] = await releasePlan(app, key);
      } on CheckFailure catch (e) {
        result['issue'] = e.code;
      } catch (_) {
        result['issue'] = 'changed';
      }
      await authorize();
      if (sid == _owner && job['key'] == key) result['job'] = job;
      return result;
    }
    if (!app.checks.enabled) throw const Denied();
    _ensure(!_locked, 'busy');
    _locked = true;
    try {
      if (['releaseVersion', 'releaseBuild'].contains(action)) {
        _ensure(
          running == null && !app.checks.busy && !app.dependencies.busy,
          'busy',
        );
        final info = await releasePlan(app, key);
        _ensure(info['fingerprint'] == data['fingerprint'], 'changed');
        await authorize();
        if (action == 'releaseVersion') {
          await _releaseVersionChange(info, authorize);
          return {'updated': true};
        }
        _ensure(
          info['suggested'] == info['version'] &&
              info['targets'].contains(data['target']),
          'version',
        );
        _stop = Cancellation();
        _owner = sid;
        job = {
          ...info,
          'id': _identifier(),
          'created': _reportTime(app.access.now()),
          'state': 'copy',
          'passed': [],
          'target': data['target'],
          'offline': data['offline'] == true,
        };
        running = _build().whenComplete(() {
          running = null;
        });
      } else {
        _ensure(
          job.isNotEmpty &&
              job['key'] == key &&
              job['id'] == data['id'] &&
              sid == _owner,
        );
        if (action == 'releaseCancel') {
          _ensure(
            [
              'copy',
              'syncLock',
              'analyze',
              'coverage',
              'packing',
              ..._releaseTools.keys,
            ].contains(job['state']),
          );
          _stop.cancel();
        } else if (action == 'releasePublish') {
          final notes = data['notes'];
          _ensure(
            running == null &&
                job['state'] == 'ready' &&
                const DeepCollectionEquality().equals(data['checks'], [
                  'notes',
                  'artifact',
                  'approval',
                ]) &&
                data['confirm'] == '${job["repository"]}@${job["tag"]}' &&
                data['sha256'] == job['sha256'] &&
                // Legacy clients omit the fingerprint. Never ignore a
                // conflicting binding when a client supplies one.
                (!data.containsKey('fingerprint') ||
                    data['fingerprint'] == job['fingerprint']) &&
                notes is String &&
                notes.trim().isNotEmpty &&
                notes.trim().runes.length <= 12000,
            'approval',
          );
          await _verify();
          await authorize();
          _progress('github');
          running = _publish(notes.trim(), authorize).whenComplete(() {
            running = null;
          });
        } else {
          _ensure(action == 'releaseStatus');
        }
      }
      return {
        'job': {...job},
      };
    } on CheckFailure {
      rethrow;
    } on Denied {
      rethrow;
    } catch (_) {
      throw const CheckFailure('changed');
    } finally {
      _locked = false;
    }
  }
}

extension _ArtifactPanel on _OperationsPage {
  Future<List<RowData>> artifactProof() async {
    requireRole(adminOnly: true);
    _allowed(op == '');
    final cards = <RowData>[];
    for (final job in app.releases.history(project)) {
      try {
        final proof = await app.releases._verifiedProof(job);
        if (proof['missing'].isNotEmpty) {
          cards.add(
            _card(job['file'], [
              'Open · Missing metadata',
              ...proof['missing'],
            ]),
          );
          continue;
        }
        cards.add(
          _card(
            job['file'],
            [
              'Passed offline test',
              job['head'],
              job['sha256'],
              '${proof["packages"].length} Packages',
            ],
            extra: {'export': _prettyJSON.convert(proof)},
          ),
        );
      } catch (_) {
        cards.add(
          _card('Open · Detection missing, incomplete or modified', [
            job['id'],
          ]),
        );
      }
    }
    return cards;
  }
}
