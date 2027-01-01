part of '../../factory_server.dart';

/// dart:io normalizes dot segments before Shelf sees the target. For the
/// read-only rehearsal listener, check the original request line first and
/// let dart:io parse the headers and body. Each connection serves one GET.
Stream<Uint8List> _previewInput(Socket socket) async* {
  final line = BytesBuilder();
  var checked = false;
  await for (final chunk in socket) {
    if (checked) {
      yield chunk;
      continue;
    }
    final end = chunk.indexOf(10);
    final count = end < 0 ? chunk.length : end + 1;
    if (line.length + count > 8192) {
      socket.destroy();
      return;
    }
    line.add(Uint8List.sublistView(chunk, 0, count));
    if (end < 0) continue;
    checked = true;
    final bytes = line.takeBytes();
    final parts = latin1.decode(bytes).trimRight().split(' ');
    var valid = false;
    if (parts.length == 3 && parts.first == 'GET' && parts[1].startsWith('/')) {
      try {
        final path = Uri.decodeComponent(parts[1].split('?').first);
        valid =
            !path.split('/').contains('..') &&
            !path.contains(r'\') &&
            !path.contains('\x00');
      } on FormatException {
        valid = false;
      }
    }
    // A non-GET method goes through the same 404 response as an absent file.
    yield valid
        ? bytes
        : Uint8List.fromList(ascii.encode('REJECT / HTTP/1.1\r\n'));
    if (count < chunk.length) yield Uint8List.sublistView(chunk, count);
  }
}

final class _PreviewSocket extends StreamView<Uint8List> implements Socket {
  _PreviewSocket(this.socket) : super(_previewInput(socket));
  final Socket socket;
  @override
  InternetAddress get address => socket.address;
  @override
  InternetAddress get remoteAddress => socket.remoteAddress;
  @override
  int get port => socket.port;
  @override
  int get remotePort => socket.remotePort;
  @override
  bool setOption(SocketOption option, bool enabled) =>
      socket.setOption(option, enabled);
  @override
  Uint8List getRawOption(RawSocketOption option) => socket.getRawOption(option);
  @override
  void setRawOption(RawSocketOption option) => socket.setRawOption(option);
  @override
  Encoding get encoding => socket.encoding;
  @override
  set encoding(Encoding value) => socket.encoding = value;
  @override
  void add(List<int> data) => socket.add(data);
  @override
  void addError(Object error, [StackTrace? trace]) =>
      socket.addError(error, trace);
  @override
  Future addStream(Stream<List<int>> stream) => socket.addStream(stream);
  @override
  void write(Object? object) => socket.write(object);
  @override
  void writeAll(Iterable objects, [String separator = ""]) =>
      socket.writeAll(objects, separator);
  @override
  void writeln([Object? object = ""]) => socket.writeln(object);
  @override
  void writeCharCode(int code) => socket.writeCharCode(code);
  @override
  Future flush() => socket.flush();
  @override
  Future get done => socket.done;
  @override
  Future close() => socket.close();
  @override
  void destroy() => socket.destroy();
}

final class _PreviewListener extends StreamView<Socket>
    implements ServerSocket {
  _PreviewListener(this.socket) : super(socket.map(_PreviewSocket.new));
  final ServerSocket socket;
  @override
  int get port => socket.port;
  @override
  InternetAddress get address => socket.address;
  @override
  Future<ServerSocket> close() => socket.close();
}

Future<HttpServer> _previewServer() {
  // Scope the adapter to this one bind. HttpServer owns and closes the socket.
  final bind = ServerSocket.bind;
  final parent = Zone.current;
  return IOOverrides.runZoned(
    () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    serverSocketBind:
        (address, port, {backlog = 0, v6Only = false, shared = false}) async {
          final socket = await parent.run(
            () => bind(
              address,
              port,
              backlog: backlog,
              v6Only: v6Only,
              shared: shared,
            ),
          );
          return _PreviewListener(socket);
        },
  );
}
