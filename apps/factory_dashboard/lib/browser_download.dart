import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'export_name.dart';

void download(String format, String content) {
  final name = exportName(format);
  if (name == null) return;
  final type = switch (name.split('.').last) {
    'csv' => 'text/csv;charset=utf-8',
    'md' => 'text/markdown;charset=utf-8',
    _ => 'application/json',
  };
  final uri = web.URL.createObjectURL(
    web.Blob([content.toJS].toJS, web.BlobPropertyBag(type: type)),
  );
  web.HTMLAnchorElement()
    ..href = uri
    ..download = name
    ..click();
  Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(uri));
}
