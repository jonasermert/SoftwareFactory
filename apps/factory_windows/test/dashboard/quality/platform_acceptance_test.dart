import 'dart:convert';

import 'package:factory_windows/dashboard/quality/acceptance_panel.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Emulated Pi remains pending and details include timings', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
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
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.textContaining('Open to the installed commit · Raspberry Pi'),
      findsOneWidget,
    );
    await t.tap(find.text('Raspberry Pi · ARM64 · Emulation'));
    await t.pumpAndSettle();
    expect(find.text('Restart · Passed · 77 ms'), findsOneWidget);
  });
}
