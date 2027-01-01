import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/quality/acceptance_panel.dart';

void main() {
  testDashboard(
    'browser selection enforces byte limit, UTF-8, cancellation and schema handoff',
    (t) async {
      List<int>? incoming;
      final uploads = <Map>[];
      await t.show(
        TestApp(
          home: ScrollArea(
            child: AcceptancePanel(
              readBytes: () async => incoming,
              request: (route, body) async {
                expect(route, 'overview');
                final args = jsonDecode(body);
                if (args['action'] == 'importAcceptance')
                  uploads.add(args['report']);
                return '{}';
              },
            ),
          ),
        ),
      );
      await t.pump();
      Future<void> upload(List<int>? bytes) async {
        incoming = bytes;
        await t.tap(see.text('Import report'));
        await t.pump();
      }

      await upload(null);
      expect(see.textContaining('Import failed'), findsNothing);
      for (final bytes in [
        utf8.encode('{'),
        utf8.encode('{"x":"${'ä' * 16381}"}'),
        [0xff, 0xff],
      ]) {
        await upload(bytes);
        expect(see.textContaining('Import failed'), findsOneComponent);
      }
      expect(uploads, isEmpty);
      final data = {
        'schema': 'softwarefactory.platform.v1',
        'target': 'web-amd64',
      };
      await upload(utf8.encode(jsonEncode(data).padRight(32768)));
      expect(uploads, [data]);
    },
  );

  testDashboard('acceptance stays readable without a file picker', (t) async {
    await t.show(
      TestApp(
        home: ScrollArea(
          child: AcceptancePanel(request: (route, body) async => '{}'),
        ),
      ),
    );
    await t.pump();
    expect(
      t
          .component<FilledButton>(see.withText(FilledButton, 'Import report'))
          .onPressed,
      isNull,
    );
    expect(see.text('No report imported yet.'), findsOneComponent);
  });
}
