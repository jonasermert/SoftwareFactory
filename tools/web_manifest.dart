import 'dart:convert';
import 'dart:io';

import 'package:factory_core/web_manifest.dart';

export 'package:factory_core/web_manifest.dart';

/// Validate before invoking the compiler. Flutter output is ignored by Git,
/// so a clean checkout alone cannot detect a concurrent dashboard rebuild.
Future<String> buildWithWebManifest(
  Directory web,
  String revision,
  File version,
  Future<void> Function() compile,
) async {
  Future<String> checkedWeb() async => jsonEncode(
    await webManifest(web, revision, version.readAsStringSync().trim()),
  );
  final manifest = await checkedWeb();
  await compile();
  if (manifest != await checkedWeb()) {
    throw StateError('Flutter output changed during build');
  }
  return manifest;
}
