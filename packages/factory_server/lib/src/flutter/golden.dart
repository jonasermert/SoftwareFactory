part of '../../factory_server.dart';

const _maxPixels = 4194304;
const _chunkSize = 48000;
void _size(int w, int h) => _allowed(w > 0 && h > 0 && w <= _maxPixels ~/ h);

Iterable<RowData> goldenParts(
  Uint8List png,
  String commit,
  String widget,
  String renderer,
  String font,
) sync* {
  final decoder = img.PngDecoder();
  final info = decoder.startDecode(png);
  _allowed(info != null);
  _size(info!.width, info.height);
  final frame = decoder.decodeFrame(0);
  _allowed(frame != null);
  final pixels = frame!
      .convert(format: img.Format.uint8, numChannels: 4)
      .getBytes(order: img.ChannelOrder.rgba);
  final packed = base64Encode(zlib.encode(pixels));
  final digest = sha256.convert(pixels).toString();
  for (int i = 0; i < packed.length; i += _chunkSize) {
    yield {
      'width': frame.width,
      'height': frame.height,
      'commit': commit,
      'widget': widget,
      'renderer': renderer,
      'font': font,
      'sha': digest,
      'part': i ~/ _chunkSize + 1,
      'total': (packed.length + _chunkSize - 1) ~/ _chunkSize,
      'data': packed.substring(i, min(i + _chunkSize, packed.length)),
    };
  }
}

/// Bound decompression during every literal, reference and raw block write.
class _PixelBuffer extends zip.OutputMemoryStream {
  _PixelBuffer(this.limit) : super(size: limit);
  final int limit;
  void check(int count) => _allowed(count >= 0 && count <= limit - length);
  @override
  void writeByte(int value) {
    check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeBackReference(int distance, int count) {
    check(count);
    super.writeBackReference(distance, count);
  }

  @override
  void writeStream(zip.InputStream stream) {
    check(stream.length);
    super.writeStream(stream);
  }
}

Uint8List unpackGolden(String data, int size) {
  _allowed(
    size > 0 &&
        size <= 4 * _maxPixels &&
        data.length <= 512 * _chunkSize &&
        data.length % 4 == 0 &&
        RegExp(r'^[A-Za-z0-9+/]*={0,2}$').hasMatch(data),
  );
  final raw = base64Decode(data);
  _allowed(
    raw.length >= 8 &&
        raw[0] & 15 == 8 &&
        raw[0] >> 4 <= 7 &&
        raw[1] & 32 == 0 &&
        (256 * raw[0] + raw[1]) % 31 == 0,
  );
  final input = zip.InputMemoryStream(
    Uint8List.sublistView(raw, 2, raw.length - 4),
  );
  final out = _PixelBuffer(size);
  final decoder = zip.Inflate.stream(input, output: out, throwOnError: true);
  _allowed(decoder.isFinished && input.isEOS && out.length == size);
  final bytes = out.getBytes();
  _allowed(
    zip.getAdler32(bytes) ==
        ByteData.sublistView(raw).getUint32(raw.length - 4),
  );
  return bytes;
}

({int count, List<int>? bounds, Uint8List pixels}) goldenDiff(
  Uint8List before,
  Uint8List after,
  int width,
) {
  _allowed(
    width > 0 &&
        before.length == after.length &&
        after.length % (4 * width) == 0,
  );
  return lab.pixelDifference(before, after, width);
}

String _png(int width, int height, Uint8List pixels) {
  final frame = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels.buffer,
    bytesOffset: pixels.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return base64Encode(img.encodePng(frame));
}

String _hexPixels(Uint8List bytes) {
  const digits = '0123456789abcdef';
  final data = Uint8List(2 * bytes.length);
  for (int i = 0; i < bytes.length; i++) {
    data[2 * i] = digits.codeUnitAt(bytes[i] >> 4);
    data[2 * i + 1] = digits.codeUnitAt(bytes[i] & 15);
  }
  return String.fromCharCodes(data);
}

Uint8List _readPixels(String rgba, int size) {
  _allowed(rgba.length == size * 2 && RegExp(r'^[a-fA-F0-9]+$').hasMatch(rgba));
  int nibble(int code) => code <= 57 ? code - 48 : (code | 32) - 87;
  final bytes = Uint8List(size);
  for (var i = 0; i < size; i++) {
    bytes[i] =
        (nibble(rgba.codeUnitAt(i * 2)) << 4) |
        nibble(rgba.codeUnitAt(i * 2 + 1));
  }
  return bytes;
}

extension _Golden on _OperationsPage {
  Future<List<RowData>> golden() async {
    final head = app.links().containsKey(project)
        ? await app.checkoutHead(project)
        : null;
    final cards = <RowData>[];
    if (operator) {
      cards.add(
        _card(
          'Flutter-Golden',
          ['Read RGBA as hex or compressed PNG parts from the CLI in order.'],
          actions: [
            _choice('Reading the picture', 'upload', '', {
              'Enter JSON': '{"widget":"Login","renderer":"skia","font":"Geist","width":1,"height":1,"rgba":"ffffffff"}',
            }),
          ],
        ),
      );
    }
    if (op == 'upload') {
      _allowed(head != null);
      final v = objectField();
      final int w = v['width'], h = v['height'];
      _size(w, h);
      final meta = {
        'widget': _safeLabel(v['widget']),
        'renderer': _safeLabel(v['renderer']),
        'font': _safeLabel(v['font']),
        'width': w,
        'height': h,
      };
      if (v.containsKey('part')) {
        final int index = v['part'], total = v['total'];
        final String chunk = v['data'];
        _allowed(
          v['commit'] == head &&
              index >= 1 &&
              index <= total &&
              total <= 512 &&
              chunk.length <= _chunkSize,
        );
        final key = _orderHash([meta, head, actor['name']]);
        final item = index == 1
            ? <String, dynamic>{}
            : await get('upload', key) ?? <String, dynamic>{};
        _allowed(
          (item['next'] ?? 1) == index &&
              (item['sha'] ?? v['sha']) == v['sha'] &&
              (item['total'] ?? total) == total,
        );
        final data = (item['data'] as String? ?? '') + chunk;
        if (index < total) {
          await save('upload', key, {
            'next': index + 1,
            'sha': v['sha'],
            'data': data,
            'total': total,
          });
          return cards..add(_card('Part $index of $total eingelesen', []));
        }
        final pixels = unpackGolden(data, w * h * 4);
        _allowed(sha256.convert(pixels).toString() == v['sha']);
        await save('upload', key, {});
        v['rgba'] = _hexPixels(pixels);
      }
      final String rgba = v['rgba'];
      _allowed(
        rgba.length == w * h * 8 && RegExp(r'^[a-fA-F0-9]+$').hasMatch(rgba),
      );
      await save('image', _orderHash(meta), {
        ...meta,
        'rgba': rgba,
        'commit': head,
      });
    }
    for (final image in await all('image')) {
      final int w = image['width'], h = image['height'];
      _size(w, h);
      final key = _orderHash(
        {...image}
          ..remove('rgba')
          ..remove('commit'),
      );
      var base = await get('baseline', key);
      if (op == 'accept' && ref == _orderHash([image, base])) {
        _allowed(head == image['commit'] && fields['Reason'].trim().isNotEmpty);
        base = {...image, 'reason': fields['Reason'], 'actor': actor['name']};
        await save('baseline', key, base);
      }
      final current = _readPixels(image['rgba'], w * h * 4);
      final frames = [_png(w, h, current)];
      var summary = 'Reference missing · open';
      if (base != null) {
        final previous = _readPixels(base['rgba'], w * h * 4);
        final delta = goldenDiff(previous, current, w);
        frames.insert(0, _png(w, h, previous));
        frames.add(_png(w, h, delta.pixels));
        summary =
            "${delta.count} different pixels · Area ${delta.bounds ?? '–'} · Baseline ${base['commit']}";
      }
      cards.add(
        _card(
          image['widget'],
          [
            "${image['renderer']} · ${image['font']} · $w×$h",
            image['commit'],
            head == image['commit'] ? summary : 'Updating required',
          ],
          extra: {'images': frames},
          actions: [
            if (operator && head == image['commit'])
              _choice(
                'Confirming the image',
                'accept',
                _orderHash([image, base]),
                {'Reason': 'Reason'},
              ),
          ],
        ),
      );
    }
    return cards;
  }
}
