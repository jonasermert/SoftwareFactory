// The only way out for the agent container. It holds the API key of the server
// and gets a personal key only for the length of one run. It forwards
// model requests to Anthropic, counts their cost and stops at the limit. The
// agent only gets a token that is worthless outside this gateway.
//
// A local run goes to a model server of the operator instead, for example
// Ollama. It costs nothing and never sees a key.
//
// The dashboard opens a run on a Unix socket that the agent cannot reach. One
// JSON line sets the token and the limit. Each request answers with a line
// about the cost so far. Closing the connection ends the run.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

const model = 'claude-opus-5-6';

/// US dollars per million tokens: input, output, cache read, cache write for
/// five minutes and for one hour.
typedef Price = ({
  double input,
  double output,
  double read,
  double write,
  double writeHour,
});
const _price = (
  input: 4.0,
  output: 20.0,
  read: 0.2,
  write: 5.0,
  writeHour: 8.0,
);

/// A refused request may be answered by a different model. Its price is not
/// known here, so it counts like the most expensive one.
const _highest = (
  input: 10.0,
  output: 50.0,
  read: 1.0,
  write: 12.5,
  writeHour: 20.0,
);
const _maxBody = 32 * 1024 * 1024;

/// Dart packages come from here. Everything else stays out of reach.
const packageHosts = {'pub.dev'};

double costOf(Map usage, {bool known = true}) {
  final price = known ? _price : _highest;
  double count(Object? value) => value is num && value > 0 ? value + 0.0 : 0;
  final created = count(usage['cache_creation_input_tokens']);
  final split = usage['cache_creation'];
  final hour = split is Map
      ? min(created, count(split['ephemeral_1h_input_tokens']))
      : 0.0;
  return (count(usage['input_tokens']) * price.input +
          count(usage['output_tokens']) * price.output +
          count(usage['cache_read_input_tokens']) * price.read +
          (created - hour) * price.write +
          hour * price.writeHour) /
      1e6;
}

/// Reads the usage from a streamed or complete answer while it passes through.
class UsageReader {
  UsageReader({required this.stream});
  final bool stream;
  final _usage = <String, dynamic>{};
  bool _known = true, _complete = false;
  int _bytes = 0;
  final _pending = <int>[];

  void add(List<int> data) {
    _bytes += data.length;
    _pending.addAll(data);
    if (!stream) return;
    var start = 0;
    for (var i = 0; i < _pending.length; i++) {
      if (_pending[i] != 10) continue;
      _line(utf8.decode(_pending.sublist(start, i), allowMalformed: true));
      start = i + 1;
    }
    _pending.removeRange(0, start);
  }

  void _line(String line) {
    if (!line.startsWith('data:')) return;
    try {
      final event = jsonDecode(line.substring(5));
      if (event is! Map) return;
      if (event['message'] case final Map message) _read(message);
      if (event['usage'] case final Map usage) _usage.addAll({...usage});
      if (event['type'] == 'message_stop') _complete = true;
    } on FormatException {
      // A damaged line costs nothing by itself. The estimate below applies.
    }
  }

  void _read(Map message) {
    if (message['usage'] case final Map usage) _usage.addAll({...usage});
    if (message['model'] case final String name)
      _known = name == model || name.startsWith('$model-');
  }

  double get cost {
    if (!stream) {
      try {
        _read(jsonDecode(utf8.decode(_pending)) as Map);
        _complete = true;
      } on Exception {
        // Falls back to the estimate.
      }
    }
    if (!_complete) {
      // An interrupted answer is billed as well, but never reported.
      final seen = _usage['output_tokens'];
      _usage['output_tokens'] = max(
        seen is num ? seen.toInt() : 0,
        _bytes ~/ 4,
      );
    }
    return costOf(_usage, known: _known);
  }
}

class Run {
  Run(
    this.token,
    this.limit,
    this.report, {
    required this.key,
    this.own = false,
    this.local = false,
  });
  final String token, key;

  /// The key belongs to the person who started the run.
  final bool own;

  /// The model runs on a computer of the operator. There is no limit.
  final bool local;
  final double limit;
  final void Function(Map<String, dynamic>) report;
  double spent = 0;
  int requests = 0;
  bool closed = false, exhausted = false;

  /// One request at a time, so that two cannot share the last cents.
  Future<void> turn = Future.value();
  void publish() => report({
    'spent': spent,
    'requests': requests,
    'own': own,
    'local': local,
    if (exhausted) 'exhausted': true,
  });
}

/// Returns the request to forward or a message that explains the refusal. A
/// local run passes no rest of the limit.
({Map<String, dynamic>? body, String? refusal}) prepare(
  Object? body,
  int bytes,
  double? left,
) {
  ({Map<String, dynamic>? body, String? refusal}) refuse(String text) =>
      (body: null, refusal: text);
  if (body is! Map<String, dynamic>) return refuse('Invalid request');
  if (body['model'] != model) return refuse('This run only uses $model');
  // These run on other servers, reach the internet or cost extra.
  const extra = ['mcp_servers', 'container', 'speed', 'service_tier'];
  if (extra.any(body.containsKey)) return refuse('Option not available here');
  final tools = body['tools'];
  if (tools != null &&
      (tools is! List ||
          tools.any(
            (tool) => tool is! Map || ![null, 'custom'].contains(tool['type']),
          )))
    return refuse('Server tools are not available here');
  final most = body['max_tokens'];
  if (most is! int || most < 1) return refuse('Invalid request');
  if (left == null) return (body: body, refusal: null);
  // Roughly four characters are one token. The answer must fit into the rest.
  final rest = left - bytes / 4 * _price.input / 1e6;
  final affordable = (rest * 1e6 / _price.output).floor();
  if (affordable < min(most, 1024)) return refuse('limit');
  return (body: {...body, 'max_tokens': min(most, affordable)}, refusal: null);
}

class Gateway {
  Gateway(
    this.key, {
    Uri? upstream,
    this.hosts = packageHosts,
    this.localUpstream,
    this.localModel = '',
    this.pause = const Duration(seconds: 30),
  }) : upstream = upstream ?? Uri.parse('https://api.anthropic.com');
  final String key;
  final Uri upstream;

  /// Server and name of the local model. Only the operator sets them.
  final Uri? localUpstream;
  final String localModel;

  /// A local answer that is silent this long gets a sign of life.
  final Duration pause;
  final Set<String> hosts;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  Run? run;

  /// One line opens the run, the end of the connection closes it.
  Future<void> control(Socket dashboard) async {
    Run? mine;
    void send(Map<String, dynamic> data) {
      try {
        dashboard.writeln(jsonEncode(data));
      } on Exception {
        // The end of the connection already closes the run.
      }
    }

    unawaited(dashboard.done.then((_) {}, onError: (_) {}));
    try {
      await for (final line
          in dashboard
              .cast<List<int>>()
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        if (mine != null) break;
        final data = jsonDecode(line);
        final token = data['token'], limit = data['limit'];
        final own = data['key'], local = data['local'] == true;
        if (local && !await _localReady()) {
          send({'error': 'local'});
        } else if (!local && own == null && key.isEmpty) {
          send({'error': 'key'});
        } else if (run != null) {
          send({'error': 'busy'});
        } else if (token is! String ||
            token.length < 32 ||
            limit is! num ||
            (local ? limit != 0 || own != null : limit <= 0) ||
            limit > 100 ||
            own != null && (own is! String || own.isEmpty)) {
          send({'error': 'invalid'});
        } else {
          run = mine = Run(
            token,
            limit.toDouble(),
            send,
            key: local ? 'local' : own as String? ?? key,
            own: own != null,
            local: local,
          );
          mine.publish();
          continue;
        }
        break;
      }
    } on Exception {
      // The run ends below.
    } finally {
      mine?.closed = true;
      if (identical(run, mine)) run = null;
      dashboard.destroy();
    }
  }

  /// Tells the person right away that the model server is off. Claude Code
  /// would retry for minutes.
  Future<bool> _localReady() async {
    final target = localUpstream;
    if (target == null || localModel.isEmpty) return false;
    try {
      final socket = await Socket.connect(
        target.host,
        target.port,
        timeout: const Duration(seconds: 5),
      );
      socket.destroy();
      return true;
    } on Exception {
      return false;
    }
  }

  Future<void> handle(HttpRequest request) async {
    try {
      if (request.method == 'CONNECT') return await _tunnel(request);
      await _model(request);
    } on Exception {
      try {
        request.response.statusCode = 502;
        await request.response.close();
      } on Object {
        // The answer had already started or the agent is gone.
      }
    }
  }

  Future<void> _refuse(HttpRequest request, int status, String text) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(
        jsonEncode({
          'type': 'error',
          'error': {'type': 'invalid_request_error', 'message': text},
        }),
      );
    await request.response.close();
  }

  Future<void> _tunnel(HttpRequest request) async {
    // For CONNECT the address arrives in place of a path.
    final target = '${request.uri}';
    final host = target.endsWith(':443')
        ? target.substring(0, target.length - 4).replaceFirst('//', '')
        : '';
    if (!hosts.contains(host)) return _refuse(request, 403, 'Address blocked');
    final out = await Socket.connect(
      host,
      443,
      timeout: const Duration(seconds: 20),
    );
    request.response.statusCode = 200;
    request.response.contentLength = -1;
    final agent = await request.response.detachSocket();
    unawaited(out.done.then((_) {}, onError: (_) {}));
    unawaited(agent.done.then((_) {}, onError: (_) {}));
    try {
      await Future.any([
        out.addStream(agent).then((_) => out.flush()),
        agent.addStream(out),
      ]);
    } finally {
      out.destroy();
      agent.destroy();
    }
  }

  Future<void> _model(HttpRequest request) async {
    final counting = request.uri.path == '/v1/messages/count_tokens';
    final current = run;
    final given =
        request.headers.value('x-api-key') ??
        request.headers.value('authorization')?.replaceFirst('Bearer ', '');
    if (current == null || given != current.token)
      return _refuse(request, 401, 'No active run');
    if (request.method != 'POST' ||
        !counting && request.uri.path != '/v1/messages')
      return _refuse(request, 404, 'Not available here');
    final bytes = <int>[];
    await for (final part in request) {
      if (bytes.length + part.length > _maxBody)
        return _refuse(request, 413, 'Request too large');
      bytes.addAll(part);
    }
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return _refuse(request, 400, 'Invalid request');
    }
    if (counting) {
      if (body is! Map<String, dynamic> || body['model'] != model)
        return _refuse(request, 400, 'This run only uses $model');
      return _forward(request, body, current, charge: false);
    }
    final before = current.turn, mine = Completer<void>();
    current.turn = mine.future;
    try {
      await before;
      if (current.closed) return await _refuse(request, 401, 'No active run');
      final ready = prepare(
        body,
        bytes.length,
        current.local ? null : current.limit - current.spent,
      );
      if (ready.refusal == 'limit') {
        current
          ..exhausted = true
          ..publish();
        return await _refuse(
          request,
          400,
          'The cost limit of this run is reached',
        );
      }
      if (ready.refusal case final text?)
        return await _refuse(request, 400, text);
      await _forward(request, ready.body!, current);
    } finally {
      mine.complete();
    }
  }

  Future<void> _forward(
    HttpRequest request,
    Map<String, dynamic> body,
    Run run, {
    bool charge = true,
  }) async {
    final target = run.local ? localUpstream! : upstream;
    final out = await _client.postUrl(
      target.replace(path: request.uri.path, query: request.uri.query),
    );
    for (final name in ['anthropic-version', 'anthropic-beta', 'accept']) {
      final value = request.headers[name];
      if (value != null) out.headers.set(name, value.join(','));
    }
    out.headers.contentType = ContentType.json;
    out.headers.set('x-api-key', run.key);
    // Claude Code keeps its usual model name. The local server gets its own.
    out.add(
      utf8.encode(jsonEncode({...body, if (run.local) 'model': localModel})),
    );
    final answer = await out.close();
    final response = request.response..statusCode = answer.statusCode;
    for (final name in ['content-type', 'request-id', 'retry-after']) {
      final value = answer.headers.value(name);
      if (value != null) response.headers.set(name, value);
    }
    response.bufferOutput = false;
    final usage = UsageReader(stream: body['stream'] == true);
    var open = true;
    // Writing to an agent that has gone away can wait forever and would block
    // every later request of the run.
    const gone = Duration(seconds: 10);
    Future<void> send(List<int> data) async {
      try {
        response.add(data);
        await response.flush().timeout(gone);
      } on Exception {
        open = false;
      }
    }

    // Servers such as Ollama send nothing while they collect a tool call. For
    // Claude Code five silent minutes are a broken connection.
    final alive = run.local && usage.stream && answer.statusCode == 200;
    final parts = StreamIterator(answer);
    var tail = '';
    try {
      while (true) {
        final next = parts.moveNext();
        // Its error counts only while the answer is still wanted.
        next.ignore();
        var waiting = alive;
        while (waiting && open && !run.closed) {
          waiting = await next
              .then((_) => false)
              .timeout(pause, onTimeout: () => true);
          // Only between two events, never inside one.
          if (waiting && (tail.isEmpty || tail.endsWith('\n\n')))
            await send(utf8.encode('event: ping\ndata: {"type":"ping"}\n\n'));
        }
        // A local model has no cost and should stop with the agent.
        if (run.local && (!open || run.closed)) break;
        if (!await next) break;
        final part = parts.current;
        usage.add(part);
        if (charge && run.closed) break;
        if (alive) {
          tail += latin1.decode(part.sublist(max(0, part.length - 2)));
          tail = tail.substring(max(0, tail.length - 2));
        }
        // Keep reading after the agent left, so the cost stays complete.
        if (open) await send(part);
      }
    } finally {
      unawaited(parts.cancel().then((_) {}, onError: (_) {}));
      if (charge && answer.statusCode == 200) {
        run
          ..spent += run.local ? 0 : usage.cost
          ..requests += 1
          ..publish();
      }
    }
    if (open) await response.close().timeout(gone);
  }
}

/// Accepts only the address of a server, without a path or sign-in data.
Uri? localAddress(String? text) {
  final uri = Uri.tryParse((text ?? '').trim());
  return uri != null &&
          const {'http', 'https'}.contains(uri.scheme) &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          const {'', '/'}.contains(uri.path) &&
          !uri.hasQuery &&
          !uri.hasFragment
      ? uri
      : null;
}

Future<ServerSocket> listen(String path) {
  final file = File(path);
  if (FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound)
    file.deleteSync();
  return ServerSocket.bind(
    InternetAddress(path, type: InternetAddressType.unix),
    0,
  );
}

Future<void> main(List<String> args) async {
  final gateway = Gateway(
    (Platform.environment['ANTHROPIC_API_KEY'] ?? '').trim(),
    upstream: args.length > 2 ? Uri.parse(args[2]) : null,
    localUpstream: localAddress(Platform.environment['AGENT_LOCAL_URL']),
    localModel: (Platform.environment['AGENT_LOCAL_MODEL'] ?? '').trim(),
  );
  final control = await listen(args.elementAtOrNull(0) ?? '/control/run.sock');
  final web = await HttpServer.bind(
    InternetAddress.anyIPv4,
    int.parse(args.elementAtOrNull(1) ?? '8080'),
  );
  web.autoCompress = false;
  web.listen((request) => unawaited(gateway.handle(request)));
  for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigint])
    signal.watch().listen((_) => exit(0));
  stdout.writeln('Agent gateway ready on port ${web.port}');
  await for (final client in control) unawaited(gateway.control(client));
}
