import 'dart:io';

const productName = String.fromEnvironment('PRODUCT_NAME');

Directory variantDirectory() {
  final base = Platform.environment['LOCALAPPDATA'];
  if (!Platform.isWindows ||
      base == null ||
      !RegExp(r'^[A-Za-z]:[\\/]').hasMatch(base)) {
    throw StateError('Windows data root unavailable');
  }
  return openVariantProfile(
    Directory(base),
    role: const String.fromEnvironment('VARIANT'),
    id: const String.fromEnvironment('VARIANT_ID'),
    product: productName,
    name: const String.fromEnvironment('DATA_DIR'),
  );
}

/// Bind a fresh application directory to one variant. This guard prevents
/// accidental reuse. Use distinct OS accounts for untrusted applications.
Directory openVariantProfile(
  Directory root, {
  required String role,
  required String id,
  required String product,
  required String name,
}) {
  final label = RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,199}$');
  if (!const {'demo', 'production'}.contains(role) ||
      id.length > 200 ||
      !RegExp(r'^[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+$').hasMatch(id) ||
      !label.hasMatch(product) ||
      !label.hasMatch(name) ||
      RegExp(
        r'^(con|aux|nul|prn|com[1-9]|lpt[1-9])$',
        caseSensitive: false,
      ).hasMatch(name)) {
    throw StateError('Invalid Windows variant configuration');
  }
  final base = Directory(root.resolveSymbolicLinksSync());
  final path = File.fromUri(base.uri.resolve(name)).path;
  final folder = Directory(path);
  FileSystemEntityType kind(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false);
  if (kind(path) == FileSystemEntityType.notFound) folder.createSync();
  if (kind(path) != FileSystemEntityType.directory ||
      folder.resolveSymbolicLinksSync() != path) {
    throw StateError('Unexpected variant profile path');
  }
  final marker = File.fromUri(folder.uri.resolve('.factory-variant'));
  final owner = 'v1/$role/$id';
  if (kind(marker.path) == FileSystemEntityType.notFound &&
      folder.listSync(followLinks: false).isEmpty) {
    marker.createSync(exclusive: true);
    marker.writeAsStringSync(owner, flush: true);
  }
  if (kind(marker.path) != FileSystemEntityType.file ||
      marker.lengthSync() != owner.length ||
      marker.readAsStringSync() != owner) {
    throw StateError('Unclaimed profile or different variant owner');
  }
  return folder;
}
