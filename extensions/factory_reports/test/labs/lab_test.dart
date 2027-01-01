import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:factory_core/factory_core.dart';
import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  final cases =
      jsonDecode(File('test/fixtures/lab_cases.json').readAsStringSync()) as Map;
  test('all installed phases have a legacy reference', () {
    expect(cases.keys, labTools.keys.map((k) => '$k'));
    expect(labTools.length, 10 * labGroups.length);
  });
  for (final e in labTools.entries) {
    test(
      'phase ${e.key} example and independently changed legacy input',
      () async {
        final fixture = cases['${e.key}'];
        final data = await evaluateLab(e.key, e.value.example);
        expect(orderHash(data), fixture['sha256'], reason: jsonEncode(data));
        if (fixture.containsKey('changed')) {
          final changed = await evaluateLab(
            e.key,
            jsonEncode(fixture['input']),
          );
          expect(
            orderHash(changed),
            fixture['changed'],
            reason: jsonEncode(changed),
          );
        }
      },
    );
  }
  dynamic result(int n, Map args) =>
      (evaluateLab(n, jsonEncode(args)) as Map)['result'];
  test('input envelope, duplicate keys, depth, integers, expansion and required fields', () {
    for (final bad in [
      '{"edges":[],"e\\u0064ges":[]}',
      '{"edges":[],"extra":1}',
      '[]',
      '{"edges":[1e500]}',
      '{"edges":[[0,0,1000000000000001]]}',
      jsonEncode({
        'edges': List.filled(513, [1, 2, 3]),
      }),
      '{"edges":${'[' * 16}0${']' * 16}}',
      ' ' * 48001,
    ]) {
      expect(() => evaluateLab(223, bad), throwsFormatException);
    }
    expect(
      () => result(232, {'paths': List.filled(160, '/long/path')}),
      throwsFormatException,
    );
    expect(
      () => result(241, {
        'colors': {'first': r'$second', 'second': r'$first'},
        'spacing': [0],
      }),
      throwsFormatException,
    );
  });
  test('scoped provider declarations, ignored strings, disposal, analyzer differences', () {
    final r = result(228, {
      'source': {
        'files': {
          'lib.dart': """
// final skipped = Provider();
final p = Provider((ref) {
final a=StreamController();
ref.onDispose(() => a.close());
final b=AnimationController();
print('ref.onDispose(b.dispose)');
return ref.read(other);});
""",
          'a.md': 'final x = Provider();',
        },
        'analyzer': [
          {'file': 'lib.dart', 'line': 5},
        ],
      },
    });
    expect(r['graph'].single['edges'].single, {
      'kind': 'read',
      'target': 'other',
      'line': 7,
    });
    expect(r['leaks'].single['name'], 'b');
    expect(r['both'], [
      ['lib.dart', 5],
    ]);
  });
  test('static nested routes, dynamic lists and ambiguous Android claims', () {
    final r = result(231, {
      'nodes': """GoRouter(routes: [GoRoute(path:'/a', routes: const <GoRoute>[GoRoute(path:':id',name:'user',parentNavigatorKey: root)])]);""",
    });
    expect(r.last, {
      'path': '/a/:id',
      'name': 'user',
      'navigator': 'root',
      'parameters': ['id'],
    });
    expect(
      () => result(231, {'nodes': 'GoRouter(routes: getRoutes())'}),
      throwsFormatException,
    );
    const xml =
        '<manifest xmlns:a="http://schemas.android.com/apk/res/android"><intent-filter><action a:name="android.intent.action.VIEW"/><category a:name="android.intent.category.BROWSABLE"/><category a:name="android.intent.category.DEFAULT"/><data a:scheme="https"/><data a:host="demo.invalid"/></intent-filter></manifest>';
    dynamic links(String manifest) => result(236, {
      'package': 'example',
      'fingerprints': ['AA'],
      'statements': {
        'manifest': manifest,
        'domains': {
          'demo.invalid': [
            {
              'relation': ['delegate_permission/common.handle_all_urls'],
              'target': {
                'namespace': 'android_app',
                'package_name': 'example',
                'sha256_cert_fingerprints': ['BB'],
              },
            },
          ],
        },
      },
    });
    expect(links(xml).single['status'], 'fingerprint');
    expect(() => links('<!DOCTYPE manifest>$xml'), throwsFormatException);
    expect(
      result(237, {
        'app': 'id',
        'details': [
          {
            'appID': 'id',
            'paths': ['NOT /hidden/[0-9]?', '/*'],
          },
        ],
        'path': '/hidden/1x',
      }),
      'excluded',
    );
  });
  test('visible focus raster, dimensions and screen reader steps', () {
    const image = {
      'size': [1, 1],
      'widget': 'save',
      'rgba': '000000ff',
    };
    dynamic compare(Map next) => result(254, {
      'before': image,
      'after': {...image, ...next},
    });
    expect(compare({})['missingFocus'], isTrue);
    expect(compare({'rgba': 'ffffffff'}), {
      'changed': 1,
      'bounds': [0, 0, 0, 0],
      'missingFocus': false,
      'diffPng': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4X8nwHwAGawJ4UoWqZwAAAABJRU5ErkJggg==',
    });
    expect(
      () => compare({
        'size': [2, 1],
      }),
      throwsFormatException,
    );
    final plan = {
      'profile': 'test',
      'steps': [
        {'gesture': 'swipe', 'label': 'Save'},
      ],
    };
    expect(
      result(258, {
        'expected': plan,
        'heard': ['Unknown'],
      })['results'].single['matched'],
      isFalse,
    );
    expect(
      () => result(258, {'expected': plan, 'heard': []}),
      throwsFormatException,
    );
  });
  test(
    'plural branches, ARB metadata, escaped controls and stale translations',
    () {
      final data = result(264, {
        'messages': {
          'locale': 'de_DE',
          'entries': {
            'label':
                'Anzahl {n, plural, =0{keine} one{eine} other{{n} Stück}}!',
            'invalid': '{n, plural, one{eins}}',
          },
        },
      });
      expect(data['invalid'], {'locale': 'de_DE', 'error': 'other'});
      expect(data['label']['examples']['0'], 'Anzahl keine!');
      expect(data['label']['examples']['1'], 'Anzahl eine!');
      expect(data['label']['examples']['100'], 'Anzahl 100 Stück!');
      const source = {
        'label': r'Hi\n{name}\t',
        '@label': {'description': 'Hi'},
      };
      expect(result(266, {'arb': source}), {
        ...source,
        'label': r'[HHii\n{name}\t]',
      });
      final original = {
        'a': 'old',
        'b': 'ok {user}',
        '@b': {'description': 'greeting'},
        'c': 'same',
      };
      dynamic exchange(String s) => result(269, {
        'original': original,
        'current': {...original, 'a': 'new'},
        'delivery': {
          'baseline': {'c': 'same'},
          'translations': {'a': 'alt', 'b': s, 'c': 'x'},
        },
      });
      final check = exchange('Hallo {user}');
      expect(check['hold'], ['a', 'c']);
      expect(check['accepted'], {'b': 'Hallo {user}'});
      expect(check['export']['b']['metadata'], original['@b']);
      expect(exchange('Hallo')['accepted'], isEmpty);
    },
  );
  test('zone transition and decimal ties independent of the host locale', () {
    dynamic clock(String time, String amount, String locale) => result(268, {
      'utc': time,
      'zone': 'Europe/Berlin',
      'amount': amount,
      'locale': locale,
    });
    expect(clock('2026-03-29T00:30:00+00:00', '1234.505', 'de-DE'), [
      '2026-03-29T01:30:00+01:00',
      '1.234,50',
    ]);
    expect(clock('2026-03-29T01:30:00Z', '1234.515', 'en'), [
      '2026-03-29T03:30:00+02:00',
      '1,234.52',
    ]);
    expect(
      () => clock('2026-03-29T00:30:00', '1234', 'de'),
      throwsFormatException,
    );
    expect(
      () => clock('2026-02-29T00:30:00Z', '1234', 'de'),
      throwsFormatException,
    );
  });
  test(
    'SQLite copy, migration interruption and read-only versioned schema',
    () {
      final root = Directory.systemTemp.createTempSync('lab ');
      addTearDown(() => root.deleteSync(recursive: true));
      final file = File('${root.path}/notes.db');
      expect(
        () => schemaSnapshot(file.path),
        throwsA(isA<sqlite.SqliteException>()),
      );
      expect(file.existsSync(), isFalse);
      final db = sqlite.sqlite3.open(file.path);
      try {
        db.execute(
          "PRAGMA user_version=2; CREATE TABLE ä(t); INSERT INTO ä VALUES ('private'); CREATE VIEW v AS SELECT * FROM ä",
        );
      } finally {
        db.close();
      }
      final bytes = file.readAsBytesSync();
      final sample = schemaSnapshot(file.path);
      expect(sample, {
        'version': 2,
        'objects': {'table:ä': 'CREATE TABLE ä(t)'},
      });
      expect(file.readAsBytesSync(), bytes);
      final diff = result(272, {
        'before': sample,
        'after': {
          'version': 3,
          'objects': {'table:ä': 'CREATE TABLE ä(t INTEGER)'},
        },
      });
      expect(
        diff['before'],
        '1f1f9735550d8d969f521a4ec019b5313a3a6a21d47e2235655a2b38b1c5357e',
      );
      expect(diff['changed'], ['table:ä']);
      final proof = {
        'platform': 'linux',
        'schema': diff['before'],
        'fixture': 'a' * 64,
        'source': 2,
        'ms': 110,
        'data': true,
        'rollback': true,
      };
      dynamic check(List rows) => result(280, {
        'schema': sample,
        'fixture': 'a' * 64,
        'platforms': ['linux'],
        'checks': rows,
      })['platforms']['linux'];
      expect(check([proof])['passed'], isTrue);
      expect(check([proof, proof])['passed'], isFalse);
      expect(result(275, {'count': 0}), {'same': true, 'rows': 0});
      expect(result(276, {'count': 500}), [1, 500, 'ok']);
      expect(result(278, {'count': 500}), [3, 1]);
      expect(() => result(278, {'count': 501}), throwsFormatException);
    },
  );
  test('foreign keys, network shaping and deterministic text seeds', () {
    final sample = result(274, {
      'seed': {'schema': 'notes-v1', 'value': 2},
      'parents': 5,
      'children': 4,
    });
    expect(sample['rows'], [
      [0, 0, ''],
      [1, 0, 'x' * 64],
      [2, 0, null],
      [3, 2, 'Exercise'],
    ]);
    expect(sample['foreignKeyErrors'], isEmpty);
    expect(
      result(281, {
        'seed': 'sample',
        'requests': 4,
        'jitter': {
          'sizes': [10, 20, 30, 40],
          'spreadMs': 20,
          'latencyMs': 3,
          'bytesPerSecond': 1000,
        },
        'drop': 0.2,
      }),
      [
        for (final ms in [23, 39, 45, 63]) {'lost': false, 'ms': ms},
      ],
    );
  });
  test('distinguish deletion from explicit null, ambiguous idempotency, offline restart and ack', () {
    final merge = result(286, {
      'base': {
        'snapshot': {'a': 'old', 'b': false},
        'rules': {'a': 'remote'},
      },
      'local': {},
      'remote': {'a': null, 'b': 42},
    });
    expect(merge['merged'], {'a': null});
    expect(merge['deferred'], ['b']);
    expect(merge['conflicts']['a']['versions'][1]['present'], isFalse);
    expect(
      () => result(283, {
        'pending': [
          ['x', 1],
        ],
        'events': [
          ['x', 2],
        ],
        'acks': [],
      }),
      throwsFormatException,
    );
    final events = [
      for (final step in [
        'offline',
        'write',
        'send',
        'online',
        'conflict',
        'restart',
        'resolve',
        'send',
        'restart',
        'ack',
        'write',
      ])
        [step, 'a'],
    ];
    final end = result(290, {'events': events});
    expect(end['consistent'], isTrue);
    expect(end['resolved'], ['a']);
    expect(end['pending'], isEmpty);
  });
  test('historical misses widen coverage, exclusive jobs and deterministic leap dates', () {
    final input = {
      'commit': 'a',
      'project': 'app',
      'complete': true,
      'changed': ['pubspec.yaml'],
      'failed': ['two'],
      'selected': ['one'],
    };
    final runs = {
      'history': [input],
      'project': 'app',
      'changed': ['pubspec.yaml'],
      'selected': ['one'],
      'allTests': ['two', 'one'],
    };
    expect(result(310, {'runs': runs})['selected'], ['one', 'two']);
    expect(
      () => result(310, {
        'runs': {
          ...runs,
          'history': [input, input],
        },
      }),
      throwsFormatException,
    );
    expect(
      result(307, {
        'requests': {
          'a': ['port'],
          'b': ['phone'],
          'c': ['port', 'phone'],
        },
      }),
      [
        ['a', 'b'],
        ['c'],
      ],
    );
    expect(
      result(304, {
        'seed': {'start': '2024-02-28', 'value': 10},
        'rows': 3,
      }),
      [
        {'id': 9361, 'date': '2024-02-28', 'parent': null},
        {'id': 533, 'date': '2024-02-29', 'parent': 9361},
        {'id': 7026, 'date': '2024-03-01', 'parent': 533},
      ],
    );
    expect(
      result(305, {
        'start': {'instant': '2026-03-28T01:30:00Z', 'zone': 'Europe/Berlin'},
        'days': 1,
      }),
      '2026-03-29T03:30:00+02:00',
    );
  });
  test(
    'edge shifts in columns, masking bounds, redaction and animation timing',
    () {
      expect(
        result(314, {
          'before': [
            [1, 1],
            [1, 1],
          ],
          'after': [
            [1, 1],
            [2, 2],
          ],
        }),
        {'changed': 2, 'edgeShift': true},
      );
      expect(
        result(316, {
          'frames': [
            [0, 'a'],
            [9, 'b'],
            [20, 'c'],
          ],
          'at': [0, 10, 20, 25],
          'tolerance': 1,
        }),
        ['a', 'b', 'c', null],
      );
      dynamic redact(List regions) => result(318, {
        'pixels': [
          [1, 2],
          [3, 4],
        ],
        'regions': regions,
      });
      expect(
        redact([
          [0, 1, 2, 1],
        ]),
        [
          [1, 2],
          [0, 0],
        ],
      );
      expect(
        () => redact([
          [1, 1, 2, 1],
        ]),
        throwsFormatException,
      );
      final mask = {
        'size': [2, 2],
        'widget': 'icon',
        'rect': [0, 1, 3, 1],
      };
      expect(
        result(313, {'bounds': mask, 'reference': mask, 'reason': 'clock'}),
        isFalse,
      );
    },
  );
  test('performance budget requires one device and all metrics, exclusions have reasons', () {
    final profile = {'device': 'one', 'journey': 'open', 'revision': 'abc'};
    final limits = {
      ...profile,
      'thresholds': {'startMs': 10, 'frameMs': 16, 'bytes': 1000},
    };
    final values = {
      ...profile,
      'measured': {'startMs': 9, 'frameMs': 17},
    };
    expect(result(330, {'limits': limits, 'values': values}), {
      'over': ['frameMs'],
      'missing': ['bytes'],
      'passed': false,
      'profile': orderHash(limits),
    });
    expect(
      () => result(330, {
        'limits': limits,
        'values': {...values, 'device': 'two'},
      }),
      throwsFormatException,
    );
    dynamic samples(String reason) => result(329, {
      'values': {
        'samples': [
          {'value': 1},
          {'value': 2},
          {'value': 5, 'exclude': reason},
        ],
      },
    });
    expect(samples('cold')['summary']['median'], 1.5);
    expect(() => samples('  '), throwsFormatException);
  });
  test(
    'Android variants, ABI inventory, bundletool errors and missing proofs',
    () {
      final data = result(336, {
        'files': {
          'paths': [r'base\lib\arm64\lib.so', 'base/assets/data'],
          'expected': {
            'arm64': ['lib.so', 'extra.so'],
            'x86': ['lib.so'],
          },
        },
      });
      expect(data['missing'], {
        'arm64': ['extra.so'],
        'x86': ['lib.so'],
      });
      expect(
        result(337, {
          'archive': 'app.aab',
          'exit_code': {'code': 1, 'reason': 'x' * 401},
        })['reason'],
        'x' * 300,
      );
      expect(
        result(340, {
          'build': {'sha256': 'a' * 64},
          'proofs': {'manifest': 'a' * 64},
        }),
        ['variants', 'install', 'sha256'],
      );
      expect(
        () => result(334, {
          'old': '<manifest/>',
          'newXml': '<!DOCTYPE manifest><manifest/>',
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'private schemes and signing information are isolated from shared records',
    () {
      final x = result(341, {
        'paths': [
          'xcuserdata/me/QA.xcscheme',
          'xcshareddata/xcschemes/Prod.xcscheme',
        ],
        'targets': ['Runner'],
      });
      expect(x['schemes'], ['Prod']);
      expect(x['localSchemes'], ['QA']);
      expect(
        result(349, {
          'metadata': {
            'team': 'public',
            'algorithm': 'PRIVATE KEY',
            'timestamp': 'bad\n',
            'other': 'ignored',
          },
        }),
        {'team': 'public'},
      );
      expect(
        result(348, {
          'entitlements': {
            'com.apple.security.files.user-selected.read-only': true,
          },
          'observed': {'read': true, 'write': true},
        }),
        ['write'],
      );
    },
  );
  test('local filename and web subpath confinement, typed parity and installation guards', () {
    dynamic file(String name, bool cancel) => result(355, {
      'content': {'text': 'start', 'name': name},
      'save': 'end',
      'cancel': cancel,
    });
    expect(file('a.txt', false)['after'], 'end');
    expect(file('b.txt', true)['after'], 'start');
    for (final path in ['../bad', r'..\bad', 'd:bad', '..']) {
      expect(() => file(path, false), throwsFormatException);
    }
    expect(
      result(353, {
        'base': '/a/',
        'links': ['%2e%2e/x', '//else.invalid/a/x', 'x?q=1'],
        'files': ['x'],
      }),
      ['%2e%2e/x', '//else.invalid/a/x'],
    );
    expect(
      result(360, {
        'fixture': 'a',
        'expected': {'key': 1},
        'results': {
          'web': [
            'a',
            {'key': 1.0},
          ],
        },
      }),
      {
        'web': ['key'],
      },
    );
    expect(
      result(358, {
        'isolated': true,
        'events': [
          ['install', 0],
          ['update', 0, 'v1', 'v2'],
          ['remove', 0],
        ],
      })['complete'],
      isFalse,
    );
  });
  test(
    'codec distinguishes scalar types, nested paths and per-device contracts',
    () {
      final data = result(362, {
        'dart': {
          'args': {
            'a': [
              1,
              {'name': true},
            ],
          },
          'reply': null,
        },
        'native': {
          'args': {
            'a': [1.0, {}],
            'b': 1,
          },
        },
      });
      expect(data, [
        'args.a[0]:type',
        'args.a[1].name:missing',
        'args.b:extra',
        'reply:missing',
      ]);
      expect(
        result(366, {
          'hex_bytes': {'previous': 'preview', 'next': null},
        }),
        {'status': 'cancel', 'preview': 'preview'},
      );
      expect(
        result(369, {
          'dart': {
            'platforms': {
              'ios': {'read': 'v2'},
            },
          },
          'before': {},
          'after': {
            'ios': {'read': 'v1'},
          },
        }),
        {
          'ios': {
            'read': [null, 'v1'],
          },
        },
      );
    },
  );
  test('workspace path escape, duplicate members, stale resolution and public package scan', () {
    for (final path in [r'C:\outside', 'a/../b', r'\\host\share', '/abs']) {
      expect(
        () => result(371, {
          'paths': [path],
          'cli': [],
          'resolution': {},
        }),
        throwsFormatException,
      );
    }
    expect(
      () => result(376, {
        'packages': ['a', 'a'],
        'links': [],
      }),
      throwsFormatException,
    );
    expect(
      result(380, {
        'group': ['b', 'a'],
        'old': {},
        'new': {'b': '2'},
        'tests': {
          'resolved': {'b': '1'},
          'passed': {'b': true},
        },
      })['missing'],
      ['a', 'b'],
    );
    expect(
      result(387, {
        'files': {
          'lib/a.dart': 5,
          'store.key': 7,
          '.env.local': 10,
          'test/a.dart': 12,
        },
        'excluded': ['test/'],
      }),
      {
        'bytes': 5,
        'files': {'lib/a.dart': 5},
      },
    );
    expect(
      result(396, {
        'data': {
          'api-key': 'private',
          'entry': r'C:\Users\alice\docs a@example.org',
        },
      }),
      {'api-key': '[redacted]', 'entry': r'~\docs [redacted]'},
    );
  });
  test('verify Ed25519 published vector, wrong message, unknown signer, short signature', () async {
    final sample = jsonDecode(labTools[398]!.example);
    Future<dynamic> verify(Map patch) async =>
        (await evaluateLab(398, jsonEncode({...sample, ...patch})))['result'];
    expect(await verify({}), 'match');
    expect(await verify({'message_hex': '7075'}), 'invalid');
    expect(await verify({'identity': 'other'}), 'unknown_identity');
    expect(await verify({'signature': '00'}), 'invalid');
  });
  test(
    'product fixture needs approval and synthetic content before replay',
    () {
      final input = {
        'approved': {
          'sample': {'approved': true, 'synthetic': true},
        },
        'steps': [
          for (final action in ['open', 'edit', 'save', 'close'])
            [action, 'sample'],
        ],
      };
      expect(result(409, input)['states']['sample'], 'closed');
      final steps = input['steps'] as List;
      final replay =
          result(409, {
                ...input,
                'steps': [
                  ...steps,
                  ['reset', 'sample'],
                  ...steps,
                ],
              })['trace']
              as List;
      expect(replay, hasLength(9));
      expect(replay[4]['state'], 'closed');
      expect(replay.take(4), replay.skip(5));
      expect(
        () => result(409, {
          ...input,
          'steps': [
            ['save', 'sample'],
          ],
        }),
        throwsFormatException,
      );
      expect(
        () => result(409, {
          ...input,
          'approved': {
            'sample': {'approved': true, 'synthetic': false},
          },
        }),
        throwsFormatException,
      );
      final proposal = result(403, {
        'given': {'fixture': 'offline'},
        'when': r'pay $1',
        'then': 'ok',
      });
      expect(proposal['ready'], isFalse);
      expect(proposal['dart'], contains('skip: true'));
      expect(
        result(403, {
          'given': {'fixture': ''},
          'when': 'save',
          'then': 'done',
        })['questions'],
        ['Given'],
      );
      expect(proposal['dart'], contains(r'pay \$1'));
    },
  );
  test('scope boundaries, mandatory context, untrusted imports, tool effects and fresh reviewer', () {
    final paths = result(412, {
      'requested': [
        'lib/main.dart',
        'lib/../other',
        'lib/cache/a',
        'library/other',
        r'lib\other',
      ],
      'allowed': ['lib'],
      'denied': ['lib/cache'],
    });
    expect(paths.values.where((v) => v == true), hasLength(1));
    expect(paths['lib/main.dart'], isTrue);
    expect(
      () => result(413, {
        'feature': 'login',
        'budget': 10,
        'sources': [
          ['api', 'login', 9, true, true],
          ['auth', 'login', 9, true, true],
        ],
      }),
      throwsFormatException,
    );
    expect(
      result(414, {
        'owner': 'operator',
        'imports': ['test'],
      })['untrusted'].single['executable'],
      isFalse,
    );
    final effects = result(415, {
      'calls': [
        ['inspect', {}],
        ['unknown', {}],
        ['write', {}],
      ],
      'registry': {
        'permissions': ['read'],
        'tools': {
          'inspect': ['read'],
          'write': ['write'],
        },
      },
    });
    expect(effects.map((v) => v['allowed']), [true, false, false]);
    expect(
      result(417, {
        'author': 'Alice',
        'prior': [' Bob '],
        'area': 'dart',
        'people': {
          'alice': ['dart'],
          'bob': ['dart'],
          'Ana': ['dart'],
        },
      }),
      ['Ana'],
    );
  });
  test('offline container bounds, digest, mount and independent results', () {
    final container = {
      'image': 'foo/image@sha256:${'a' * 64}',
      'project': {
        'name': 'app',
        'mounts': ['/work'],
      },
    };
    expect(result(423, container), contains('--network=none'));
    expect(
      () => result(423, {
        ...container,
        'project': {
          'name': 'app',
          'mounts': ['/work', '/home'],
        },
      }),
      throwsFormatException,
    );
    expect(
      () => result(424, {'cpu': 2, 'memory_mb': 127, 'seconds': 3}),
      throwsFormatException,
    );
    expect(
      result(428, {
        'changes': {
          'b': {
            'a': [2, 2],
          },
          'a': {
            'a': [2, 3],
          },
        },
      }),
      [
        {
          'line': 2,
          'path': 'a',
          'tasks': ['a', 'b'],
        },
      ],
    );
    expect(
      result(430, {
        'source': 'same',
        'runner': 'same',
        'spec': {
          'tools': {'a': 'ok'},
          'tests': {},
        },
        'actual': {},
      }),
      {
        'independent': false,
        'tools': ['a'],
        'tests': [],
      },
    );
  });
  test('PR dependencies, shared commits, cycle report and branch-specific integration', () {
    final data = result(436, {
      'prs': {
        'a': [
          'main',
          ['x'],
          [],
        ],
        'b': [
          'a',
          ['x', 'y'],
          ['external'],
        ],
      },
    });
    expect(data['order'], ['a', 'external', 'b']);
    expect(data['shared']['b'], ['x']);
    expect(
      result(436, {
        'prs': {
          'a': ['b', [], []],
          'b': ['a', [], []],
        },
      })['cycle'],
      ['a', 'b', 'a'],
    );
    final audit = result(440, {
      'planned': {'a': 'main', 'b': 'dev'},
      'merged': {'a': 'dev', 'b': 'dev'},
      'opened': ['a'],
      'expected': {'x': 'sha'},
      'files': {},
    });
    expect(audit, {
      'unmerged': ['a'],
      'remaining': ['a'],
      'drift': ['x'],
    });
  });
  test('release decisions require exact artifacts, version progression and evidence', () {
    expect(
      () => result(442, {
        'semver': '1.0.0',
        'android': {
          'next': 2,
          'used': [2],
        },
        'apple': 1,
      }),
      throwsFormatException,
    );
    expect(
      result(449, {
        'groups': [
          ['a', 12, 0, 500],
          ['b', 12, 1, 100],
          ['c', 12, 0, 100],
        ],
        'hours': 10,
        'threshold': 0.01,
      }),
      [
        ['a', 'next'],
        ['b', 'stop'],
      ],
    );
    final candidate = {
      'artifacts': ['a'],
      'approved': ['a'],
      'owner': 'one',
      'proof': 'test',
      'risk': 'known',
      'rollback': 'restore',
    };
    final row = result(450, {
      'platforms': {'web': candidate},
    })['web'];
    expect(row['decision'], isNull);
    expect(row['eligible'], ['a']);
    expect(
      () => result(450, {
        'platforms': {
          'web': {
            ...candidate,
            'approved': ['b'],
          },
        },
      }),
      throwsFormatException,
    );
  });
  test('store fixtures reject private and unapproved screenshots and unsafe grouping', () {
    expect(
      result(452, {
        'devices': ['phone'],
        'locales': ['de'],
        'screens': ['a', 'b'],
        'approved': {
          'a': {'approved': true, 'private': true, 'fixture': 'private'},
          'b': {'approved': true, 'private': false, 'fixture': 'qa'},
        },
      }),
      [
        ['phone', 'de', 'b', 'qa'],
      ],
    );
    expect(
      () => result(459, {
        'entries': [
          ['store', 'fr', '../escape', 'x', true],
        ],
      }),
      throwsFormatException,
    );
    expect(
      result(453, {
        'version': 'one',
        'size': [400, 300, 1024],
        'minimum': [10, 10],
        'ratio': [3, 4],
        'max_bytes': 1024,
      })['issue'],
      'orientation',
    );
  });
  test(
    'diagnostics group scrubbed frame locations and protect restricted metrics',
    () {
      dynamic fingerprint(String id, String frame) => result(464, {
        'error': 'Failure uid=$id',
        'component': 'auth',
        'frames': [frame],
      });
      expect(
        fingerprint('alice', '/a/b.dart:2:4?private'),
        fingerprint('bob', r'C:\path\b.dart:8'),
      );
      final rows = result(461, {
        'raw': '{"platform":"mac","secret":"value"}\n\n{"version":"1"}',
      });
      expect(rows.first, {
        'assigned': false,
        'version': null,
        'platform': 'mac',
      });
      final published = result(480, {
        'rows': [
          {
            'goal': 'release',
            'local': 'private',
            'metrics': [
              {'value': 1, 'approved': true, 'proof': 'sha'},
              {'value': 2, 'approved': false, 'proof': 'sha'},
            ],
          },
        ],
      });
      expect(published.single, {
        'goal': 'release',
        'metrics': [
          {'value': 1, 'proof': 'sha'},
        ],
      });
    },
  );
  test(
    'capacity, critical path and retention preserve the last valid backup',
    () {
      expect(
        result(473, {
          'windows': {
            'a': {
              'available': [
                [1, 8],
                [6, 9],
              ],
              'absent': [
                [4, 6],
              ],
            },
          },
          'load': {'a': 2},
        }),
        {'a': 4},
      );
      expect(
        result(475, {
          'tasks': {
            'build': [2, []],
            'test': [
              4,
              ['build'],
            ],
            'ship': [
              1,
              ['test'],
            ],
          },
          'deadline': 9,
        }),
        {
          'path': ['build', 'test', 'ship'],
          'finish': 7,
          'buffer': 2,
        },
      );
      expect(
        () => result(475, {
          'tasks': {
            'a': [
              2,
              ['a'],
            ],
          },
          'deadline': 9,
        }),
        throwsFormatException,
      );
      expect(
        result(484, {
          'backups': [
            [2, 100, true],
            [1, 1, true],
          ],
          'limit': 10,
          'count': 2,
        }),
        {
          'last': 2,
          'keep': [2],
          'bytes': 100,
          'latest_at_risk': true,
          'blocked': true,
        },
      );
      expect(
        result(486, {
          'jobs': ['a'],
          'receipts': [],
          'available': [],
        }),
        {'a': 'wait'},
      );
    },
  );
  test('only flag directional widgets without a mirrored counterpart', () {
    expect(
      result(267, {
        'widgets': [
          ['back', 'left', false],
          ['next', 'right', true],
        ],
      }),
      ['back'],
    );
  });

  test('phase 500 requires full evidence, independent reviewers, timely and explicit decisions', () {
    final row = {
      'project': 'app',
      'author': 'one',
      'reviewer': 'two',
      'proof': 'artifact',
      'date': '2026-03-10',
      'commit': 'abc',
      'limits': [],
    };
    final review = {
      'actor': 'qa',
      'reason': 'review',
      'priorities': ['monitor'],
      'verdict': 'approve',
      'commit': 'abc',
      'date': '2026-03-10',
    };
    final evidence = {
      for (final start in [208, 211, ...labGroups.keys])
        '$start': {
          ...row,
          'phases': List.generate(start == 208 ? 3 : 10, (i) => start + i),
        },
    };
    dynamic assess(Map values) => result(500, {
      'as_of': '2026-03-11',
      'max_age': 1,
      'commit': 'abc',
      'evidence': values,
    });
    final deferred = assess({
      'review': {...review, 'verdict': 'defer'},
    });
    expect(deferred['decision'], isNull);
    expect(deferred['recordedReview']['verdict'], 'defer');
    expect(() => assess({'review': review}), throwsFormatException);
    final accepted = assess({...evidence, 'review': review});
    expect(accepted['open'], isEmpty);
    expect(accepted['decision'], isNull);
    expect(accepted['recordedReview']['verdict'], 'approve');
    final incomplete = {
      ...evidence,
      '221': {...evidence['221']!, 'reviewer': ' ONE ', 'date': '2026-03-01'},
    };
    expect(assess(incomplete)['open'], [221]);
    expect(
      () => assess({...incomplete, 'review': review}),
      throwsFormatException,
    );
  });
  test(
    'the complete catalog normalizes input and rejects invalid envelopes',
    () async {
      expect(labTools.keys, orderedEquals(List.generate(280, (i) => 221 + i)));
      final tooLarge = ' ' * 48001;
      for (final group in labGroups.keys) {
        for (var n = group; n < group + 10; n++) {
          final tool = labTools[n]!;
          final raw = tool.example;
          final normalized = orderJson(jsonDecode(raw));
          final original = await evaluateLab(n, raw);
          final data = await evaluateLab(n, normalized);
          expect(
            (data['phase'], data['issue'], data['title']),
            (n, tool.issue, tool.title),
          );
          expect(original, data, reason: 'phase $n');
          for (final bad in [
            '{"x":1,"x":2}',
            '[]',
            '$raw!',
            tooLarge,
            '{"unknown":0}',
          ]) {
            await expectLater(
              Future.sync(() => evaluateLab(n, bad)),
              throwsFormatException,
              reason: 'phase $n',
            );
          }
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test('duplicate sample fields, nonfinite numbers and isolated surrogates fail', () {
    final raw = labTools[221]!.example.trim();
    final entry = (jsonDecode(raw) as Map).entries.first;
    for (final invalid in [
      '{${jsonEncode(entry.key)}:${jsonEncode(entry.value)},${raw.substring(1)}',
      for (final n in ['NaN', 'Infinity', '-Infinity', '1e999'])
        '{"nested":[$n]}',
      String.fromCharCode(0xd800),
    ]) {
      expect(() => evaluateLab(221, invalid), throwsFormatException);
    }
  });
}
