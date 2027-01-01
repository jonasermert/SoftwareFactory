import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final file = File('infrastructure/n8n/examples/issue-drafts.json');
  final flow = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final nodes = {
    for (final node in flow['nodes'] as List) node['name'] as String: node,
  };
  final settings = {
    for (final row
        in nodes['Your settings']!['parameters']['assignments']['assignments'])
      row['name']: row['value'],
  };
  List<String> next(String name) => [
    for (final output in flow['connections'][name]['main'])
      for (final target in output) target['node'] as String,
  ];

  test('issue drafts ship inactive and without personal data', () {
    expect(flow['active'], isFalse);
    expect(flow.containsKey('pinData'), isFalse);
    expect(flow.containsKey('staticData'), isFalse);
    expect(nodes.values.where((n) => n.containsKey('credentials')), isEmpty);
    expect(settings['repository'], 'your-name/your-repository');
    expect(settings['chatWebhook'], startsWith('https://chat.example.com/'));
  });

  test('issue text goes to the local model and the chosen chat only', () {
    final urls = {
      for (final node in nodes.values)
        if (node['type'] == 'n8n-nodes-base.httpRequest')
          node['name']: node['parameters'],
    };
    expect(urls.keys, [
      'Read open issues',
      'Ask local model',
      'Send chat message',
    ]);
    // Without a method the node sends GET, so GitHub is only read.
    expect(urls['Read open issues'].containsKey('method'), isFalse);
    expect(
      urls['Read open issues']['url'],
      startsWith('=https://api.github.com/repos/'),
    );
    expect(urls['Ask local model']['url'], contains('.ollama }}/api/chat'));
    expect(urls['Send chat message']['url'], endsWith('.chatWebhook }}'));
    expect(settings['ollama'], 'http://ollama:11434');
    for (final call in urls.values)
      expect(
        call['options']['redirect']['redirect']['followRedirects'],
        isFalse,
      );
  });

  test('a draft carries no links or mentions from the issue', () {
    final code = nodes['Write drafts']!['parameters']['jsCode'] as String;
    expect(code, contains("'[link removed]'"));
    expect(code, contains("replace(/@/g, '(at)')"));
  });

  test('an issue is remembered only after its draft was delivered', () {
    expect(next('Write drafts'), ['Send chat message']);
    expect(nodes['Send chat message']!['onError'], 'continueErrorOutput');
    expect(next('Send chat message'), [
      'Remember sent issues',
      'Message not sent',
    ]);
    final writers = [
      for (final node in nodes.values)
        if ('${node['parameters']['jsCode']}'.contains('memory.done ='))
          node['name'],
    ];
    expect(writers, ['Remember sent issues']);
  });

  test('the model service is opt-in and publishes no port', () {
    final compose =
        loadYaml(File('compose/compose.ollama.yaml').readAsStringSync()) as Map;
    expect(compose['services'].keys, ['ollama']);
    final model = compose['services']['ollama'] as Map;
    expect(model['profiles'], ['automation']);
    expect(model['image'], startsWith(r'${OLLAMA_IMAGE:?'));
    for (final key in ['ports', 'privileged', 'network_mode', 'environment'])
      expect(model.containsKey(key), isFalse);
    expect(model['cap_drop'], ['ALL']);
    expect(model['security_opt'], ['no-new-privileges:true']);
  });
}
