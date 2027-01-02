import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/quality/acceptance_panel.dart';

void main() {
  testDashboard('Emulated Pi remains pending and details include timings', (
    t,
  ) async {
    await t.show(
      TestApp(
        home: ScrollArea(
          child: AcceptancePanel(
            pick: () async => null,
            request: (route, body) async => jsonEncode({
              'platforms': {
                'labels': {
                  'pi-arm64': 'Raspberry Pi · ARM64',
                  'emulated': 'Emulation',
                  'restart': 'Restart',
                },
                'pending': ['pi-arm64'],
                'results': [
                  {
                    'target': 'pi-arm64',
                    'mode': 'emulated',
                    'commit': 'e' * 40,
                    'passed': true,
                    'current': true,
                    'accepted': false,
                    'version': '2.0.0',
                    'createdAt': '2025-01-01T10:00:00Z',
                    'runtime': '27.0.1',
                    'checks': {
                      'restart': {'status': 'passed', 'ms': 77},
                    },
                  },
                ],
              },
            }),
          ),
        ),
      ),
    );
    await t.pump();
    expect(
      see.textContaining('Open to the installed commit · Raspberry Pi'),
      findsOneComponent,
    );
    await t.tap(see.text('Raspberry Pi · ARM64 · Emulation'));
    await t.pump();
    expect(see.text('Restart · Passed · 77 ms'), findsOneComponent);
  });
}
