import 'dart:convert';

import 'package:factory_windows/dashboard/projects/project_terminal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('CLI uses the selected checkout and confirms a preview', (
    tester,
  ) async {
    final calls = <String>[];
    Future<String> request(String path, String body) async {
      final data = jsonDecode(body) as Map;
      expect(path, 'overview');
      expect(data['project'], 'demo');
      calls.add(data['op'] as String);
      if (data['op'] == 'list') {
        return jsonEncode({
          'projects': ['demo'],
          'jobs': [],
          'commands': [],
          'configured': true,
          'readiness': {
            'ready': true,
            'verified': true,
            'commit': '0123456789',
            'write': true,
            'checks': false,
          },
        });
      }
      final preview = data['op'] == 'start';
      if (!preview) expect(data['id'], 'one');
      return jsonEncode({
        'id': 'one',
        'project': 'demo',
        'command': 'cli generate model user',
        'output': 'user.dart',
        'elapsed': 1,
        'state': preview ? 'preview' : 'applied',
        'confirm': preview,
        'code': 0,
      });
    }

    await tester.pumpWidget(
      MaterialApp(
        home: ProjectTerminal(initial: 'demo', request: request),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start-up ready'), findsOneWidget);
    expect(find.text('Check runs · locked'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'cli generate model user');
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply preview in demo'));
    await tester.pumpAndSettle();
    expect(calls, ['list', 'start', 'confirm']);
    expect(find.textContaining('Taken over'), findsOneWidget);
  });
}
