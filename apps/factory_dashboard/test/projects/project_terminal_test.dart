import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/projects/project_terminal.dart';

void main() {
  testDashboard('CLI uses the selected checkout and confirms a preview', (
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

    await tester.show(
      TestApp(
        home: ProjectTerminal(initial: 'demo', request: request),
      ),
    );
    await tester.pump();
    expect(see.text('Start-up ready'), findsOneComponent);
    expect(see.text('Check runs · locked'), findsOneComponent);
    await tester.enterText(see.byType(TextField), 'cli generate model user');
    await tester.tap(see.text('Start'));
    await tester.pump();
    await tester.tap(see.text('Apply preview in demo'));
    await tester.pump();
    expect(calls, ['list', 'start', 'confirm']);
    expect(see.textContaining('Taken over'), findsOneComponent);
  });
}
