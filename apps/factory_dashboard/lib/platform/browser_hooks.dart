import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

export 'browser_download.dart';
export 'browser_transport.dart';

void downloadBuild(String id) {
  if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id))
    throw const FormatException('Invalid build ID');
  web.HTMLAnchorElement()
    ..href = '/api/release-build/$id'
    ..download = ''
    ..click();
}

({bool files, bool downloads})? browserCapabilities() {
  final file = globalContext.getProperty<JSObject?>('File'.toJS);
  final url = globalContext.getProperty<JSObject?>('URL'.toJS);
  return (
    files:
        file?.getProperty<JSObject?>('prototype'.toJS)?.has('arrayBuffer') ==
        true,
    downloads:
        url?.has('createObjectURL') == true &&
        web.HTMLAnchorElement().has('download'),
  );
}

Future<List<int>?> Function()? get webReportReader =>
    browserCapabilities()?.files == true ? _readReport : null;

Future<List<int>?> _readReport() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.json,application/json'
    ..hidden = true.toJS;
  final picked = Completer<web.File?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      if (!picked.isCompleted) picked.complete(input.files?.item(0));
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!picked.isCompleted) picked.complete(null);
    }).toJS,
  );
  web.document.body!.append(input);
  try {
    input.click();
    final selected = await picked.future.timeout(
      const Duration(minutes: 5),
      onTimeout: () => null,
    );
    if (selected == null) return null;
    if (selected.size > 32768) throw const FormatException();
    return (await selected.arrayBuffer().toDart).toDart.asUint8List();
  } finally {
    input.remove();
  }
}
