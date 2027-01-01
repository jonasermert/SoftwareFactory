import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final compose =
      loadYaml(File('compose/compose.n8n.yaml').readAsStringSync()) as Map;
  final services = compose['services'] as Map;
  final n8n = services['n8n'] as Map;

  test('automation is opt-in and its editor remains local', () {
    final defaults = loadYaml(
      File('compose/compose.dart.yaml').readAsStringSync(),
    );
    expect(defaults['services'], isNot(contains('n8n')));
    expect(services.keys, unorderedEquals(['dashboard', 'n8n']));
    expect(n8n['profiles'], ['automation']);
    expect(n8n['ports'], ['127.0.0.1:5678:5678']);
    expect(n8n['image'], startsWith(r'${N8N_IMAGE:?'));
    expect(n8n.containsKey('privileged'), isFalse);
    expect(n8n['cap_drop'], ['ALL']);
    expect(n8n['security_opt'], ['no-new-privileges:true']);
    expect(
      n8n['volumes'],
      unorderedEquals([
        'n8n_data:/home/node/.n8n',
        '../infrastructure/n8n/workflows:/workflows:ro',
      ]),
    );
    expect(compose['volumes'], contains('n8n_data'));
  });

  test('n8n Cloud adds a private tunnel without opening a port', () {
    final cloud = loadYaml(
      File('compose/compose.n8n-cloud.yaml').readAsStringSync(),
    ) as Map;
    final tunnel = cloud['services']['tunnel'] as Map;
    expect(cloud['services'].keys, unorderedEquals(['dashboard', 'tunnel']));
    expect(cloud['services']['dashboard'].keys, ['environment']);
    expect(tunnel['profiles'], ['cloudflare']);
    for (final key in ['ports', 'volumes', 'privileged', 'network_mode'])
      expect(tunnel.containsKey(key), isFalse);
    expect(tunnel['environment'].keys, ['TUNNEL_TOKEN']);
    expect(tunnel['read_only'], isTrue);
    expect(tunnel['cap_drop'], ['ALL']);
  });

  test('each service sees only its own credential configuration', () {
    final editor = n8n['environment'] as Map;
    expect(editor['N8N_ENCRYPTION_KEY'], startsWith(r'${N8N_ENCRYPTION_KEY:?'));
    expect(editor['N8N_BLOCK_ENV_ACCESS_IN_NODE'], 'true');
    expect(editor['N8N_DIAGNOSTICS_ENABLED'], 'false');
    expect(editor.keys.where((key) => key.startsWith('FACTORY_')), isEmpty);
    expect(services['dashboard'], {
      'environment': {
        'FACTORY_N8N_COMPOSE': '1',
        'FACTORY_N8N_PROJECT': r'${FACTORY_N8N_PROJECT:-softwarefactory}',
        'FACTORY_N8N_SHA256': r'${FACTORY_N8N_SHA256:-}',
      },
    });
  });
}
