import 'dart:convert';

import 'package:factory_windows/dashboard/setup/backup_panel.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('only a new, sealed manual backup is confirmed', (t) async {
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
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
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
      ),
    );
    await t.pumpAndSettle();
    const error =
        'Backup not confirmed. Refresh the list and check disk space and write permissions.';
    Future<void> create(String name, List<Map> entries) async {
      reply = {'created': name, 'backups': entries};
      await t.tap(find.text('Creating a secure'));
      await t.pumpAndSettle();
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
      expect(find.textContaining('Backup created'), findsNothing);
      expect(find.text(error), findsOneWidget);
      expect(find.text(old), findsOneWidget);
      expect(find.text(file), findsNothing);
    }
    await create(file, [previous, entry]);
    expect(find.text(error), findsNothing);
    expect(find.text('Backup created · $file'), findsOneWidget);
    expect(find.text('Prepare trial'), findsNWidgets(2));
    await create(file, [previous, entry]);
    expect(find.text(error), findsOneWidget);
    expect(find.textContaining('Backup created'), findsNothing);
  });
  testWidgets(
    'Inventory errors do not render a trial or expose malformed entries',
    (t) async {
      const file = 'manual-20261219-180000-00000000.sqlite3';
      final digest = 'b' * 64;
      final entry = {'file': file, 'sha256': digest, 'eligible': true};
      var inventory = <dynamic>[];
      await t.pumpWidget(
        MaterialApp(
          theme: factoryTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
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
        ),
      );
      await t.pumpAndSettle();
      const error =
          'Backups not available. Check storage space and access rights.';
      Future<void> refresh(dynamic row) async {
        inventory = [row];
        await t.tap(find.text('Update list'));
        await t.pumpAndSettle();
        expect(find.text('Trial passed'), findsNothing);
      }

      for (final bad in [
        null,
        {...entry, 'sha256': 'x'},
        {...entry, 'at': 'invalid'},
        {...entry, 'file': '../$file'},
        {...entry, 'file': 'manual-20261219-180000-00000000.sqlite3.tmp'},
      ]) {
        await refresh(bad);
        expect(find.text(error), findsOneWidget);
        expect(find.text('Prepare trial'), findsNothing);
      }
      await refresh({'file': file, 'eligible': false});
      expect(find.text(error), findsNothing);
      expect(
        find.text('Locked · File, scheme or checksum incorrect'),
        findsOneWidget,
      );
      await refresh({
        ...entry,
        'legacy': true,
        'at': '2026-12-19T18:00:00+00:00',
        'size': 100,
        'schema': 1,
      });
      expect(
        find.text('No stored checksum. Compare with a trusted copy.'),
        findsOneWidget,
      );
      expect(find.text('Prepare trial'), findsOneWidget);
    },
  );

  testWidgets(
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
      await t.pumpWidget(
        MaterialApp(
          theme: factoryTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: BackupPanel(
                request: (_, body) async => jsonEncode({
                  'backups': [item],
                  if (jsonDecode(body)['action'] == 'probeBackup') ...reply,
                }),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> trial() async {
        for (final label in ['Prepare trial', 'Starting the sample']) {
          await t.tap(find.text(label));
          await t.pumpAndSettle();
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
        expect(find.text('Trial passed'), findsNothing);
        expect(find.text(error), findsOneWidget);
      }
      reply = {'report': valid};
      await trial();
      expect(find.text(error), findsNothing);
      expect(
        t.getSemantics(find.text('Trial passed')),
        matchesSemantics(label: 'Trial passed', isLiveRegion: true),
      );
    },
  );
  testWidgets('Only a confirmed rehearsal sends the selected checksum', (
    t,
  ) async {
    final requests = <Map>[];
    const file = 'manual-20261219-180000-00000000.sqlite3';
    final hash = 'a' * 64;
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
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
      ),
    );
    await t.pumpAndSettle();
    for (final label in [
      'Prepare trial',
      'Cancel',
      'Prepare trial',
      'Starting the sample',
    ]) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(requests, [
      {'action': 'backups'},
      {'action': 'probeBackup', 'file': file, 'sha256': hash},
    ]);
    expect(find.text('Trial passed'), findsOneWidget);
    expect(find.textContaining('2 Tasks'), findsOneWidget);
  });
}
