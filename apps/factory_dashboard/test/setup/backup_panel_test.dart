import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/setup/backup_panel.dart';

void main() {
  testDashboard('only a new, sealed manual backup is confirmed', (t) async {
    const file = 'manual-20261225-013000-abcdef12.sqlite3';
    const old = 'manual-20261218-154000-50ede412.sqlite3';
    const daily = 'daily-20261225-013000-abcdef12.sqlite3';
    final entry = {
      'file': file,
      'sha256': 'c' * 64,
      'eligible': true,
      'size': 4096,
      'schema': 1,
      'legacy': false,
      'at': '2026-12-25T01:30:00Z',
    };
    final previous = {...entry, 'file': old};
    var reply = <String, dynamic>{};
    await t.show(
      TestApp(
        home: ScrollArea(
          child: BackupPanel(
            request: (_, body) async => jsonEncode(
              jsonDecode(body)['action'] == 'backups'
                  ? {
                      'backups': [previous],
                    }
                  : reply,
            ),
          ),
        ),
      ),
    );
    await t.pump();
    const error =
        'Backup not confirmed. Refresh the list and check disk space and write permissions.';
    Future<void> create(String name, List<Map> entries) async {
      reply = {'created': name, 'backups': entries};
      await t.tap(see.text('Creating a secure'));
      await t.pump();
    }

    for (final (name, entries) in [
      (file, [previous]),
      (old, [previous]),
      (
        daily,
        [
          {...entry, 'file': daily},
        ],
      ),
      (file, [entry, entry]),
      for (final change in [
        {'eligible': false},
        {'legacy': true},
        {'legacy': null},
        {'size': 0},
        {'at': null},
        {'schema': 2},
        {'sha256': 'bad'},
      ])
        (
          file,
          [
            {...entry, ...change},
          ],
        ),
    ]) {
      await create(name, entries);
      expect(see.textContaining('Backup created'), findsNothing);
      expect(see.text(error), findsOneComponent);
      expect(see.text(old), findsOneComponent);
      expect(see.text(file), findsNothing);
    }
    await create(file, [previous, entry]);
    expect(see.text(error), findsNothing);
    expect(see.text('Backup created · $file'), findsOneComponent);
    expect(see.text('Prepare trial'), findsNComponents(2));
    await create(file, [previous, entry]);
    expect(see.text(error), findsOneComponent);
    expect(see.textContaining('Backup created'), findsNothing);
  });
  testDashboard(
    'Inventory errors do not render a trial or expose malformed entries',
    (t) async {
      const file = 'manual-20261219-180000-00000000.sqlite3';
      final digest = 'b' * 64;
      final entry = {'file': file, 'sha256': digest, 'eligible': true};
      var inventory = <dynamic>[];
      await t.show(
        TestApp(
          home: ScrollArea(
            child: BackupPanel(
              request: (_, body) async => jsonEncode({
                'backups': inventory,
                'report': {
                  'file': file,
                  'sha256': digest,
                  'tasks': 1,
                  'comments': 0,
                  'pilot': [],
                },
              }),
            ),
          ),
        ),
      );
      await t.pump();
      const error =
          'Backups not available. Check storage space and access rights.';
      Future<void> refresh(dynamic row) async {
        inventory = [row];
        await t.tap(see.text('Update list'));
        await t.pump();
        expect(see.text('Trial passed'), findsNothing);
      }

      for (final bad in [
        null,
        {...entry, 'sha256': 'x'},
        {...entry, 'at': 'invalid'},
        {...entry, 'file': '../$file'},
        {...entry, 'file': 'manual-20261219-180000-00000000.sqlite3.tmp'},
      ]) {
        await refresh(bad);
        expect(see.text(error), findsOneComponent);
        expect(see.text('Prepare trial'), findsNothing);
      }
      await refresh({'file': file, 'eligible': false});
      expect(see.text(error), findsNothing);
      expect(
        see.text('Locked · File, scheme or checksum incorrect'),
        findsOneComponent,
      );
      await refresh({
        ...entry,
        'legacy': true,
        'at': '2026-12-19T18:00:00+00:00',
        'size': 100,
        'schema': 1,
      });
      expect(
        see.text('No stored checksum. Compare with a trusted copy.'),
        findsOneComponent,
      );
      expect(see.text('Prepare trial'), findsOneComponent);
    },
  );

  testDashboard(
    'A trial only passes for the selected file and digest with complete counts',
    (t) async {
      const file = 'daily-20261219-180000-00000000.sqlite3';
      final digest = 'a' * 64;
      final item = {'file': file, 'sha256': digest, 'eligible': true};
      final valid = {
        'file': file,
        'sha256': digest,
        'tasks': 1,
        'comments': 0,
        'pilot': ['pilot_state'],
      };
      var reply = <String, dynamic>{};
      await t.show(
        TestApp(
          home: ScrollArea(
            child: BackupPanel(
              request: (_, body) async => jsonEncode({
                'backups': [item],
                if (jsonDecode(body)['action'] == 'probeBackup') ...reply,
              }),
            ),
          ),
        ),
      );
      await t.pump();
      Future<void> trial() async {
        for (final label in ['Prepare trial', 'Starting the sample']) {
          await t.tap(see.text(label));
          await t.pump();
        }
      }

      const error = 'Trial rejected. Check the checksum, schema and contents.';
      for (final invalid in [
        {
          'report': {...valid, 'sha256': 'b' * 64},
        },
        {
          'report': {...valid, 'file': 'other.sqlite3'},
        },
        {
          'report': {...valid, 'tasks': -1},
        },
        {
          'report': {...valid, 'comments': '0'},
        },
        {
          'report': {...valid, 'pilot': null},
        },
        {'report': valid, 'error': 'backup-invalid'},
        <String, dynamic>{},
      ]) {
        reply = invalid;
        await trial();
        expect(see.text('Trial passed'), findsNothing);
        expect(see.text(error), findsOneComponent);
      }
      reply = {'report': valid};
      await trial();
      expect(see.text(error), findsNothing);
      expect(t.rolesAround(see.text('Trial passed')), contains('status'));
    },
  );
  testDashboard('Only a confirmed rehearsal sends the selected checksum', (
    t,
  ) async {
    final requests = <Map>[];
    const file = 'manual-20261219-180000-00000000.sqlite3';
    final hash = 'a' * 64;
    await t.show(
      TestApp(
        home: ScrollArea(
          child: BackupPanel(
            request: (route, body) async {
              expect(route, 'overview');
              final data = jsonDecode(body);
              requests.add(data);
              return jsonEncode({
                'backups': [
                  {'file': file, 'sha256': hash, 'eligible': true},
                ],
                if (data['action'] == 'probeBackup')
                  'report': {
                    'file': file,
                    'sha256': hash,
                    'tasks': 2,
                    'comments': 1,
                    'pilot': [],
                  },
              });
            },
          ),
        ),
      ),
    );
    await t.pump();
    for (final label in [
      'Prepare trial',
      'Cancel',
      'Prepare trial',
      'Starting the sample',
    ]) {
      await t.tap(see.text(label));
      await t.pump();
    }
    expect(requests, [
      {'action': 'backups'},
      {'action': 'probeBackup', 'file': file, 'sha256': hash},
    ]);
    expect(see.text('Trial passed'), findsOneComponent);
    expect(see.textContaining('2 Tasks'), findsOneComponent);
  });
}
