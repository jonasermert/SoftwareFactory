import 'dart:io';

Future<String?> saveBench(
  String format,
  String content,
  Future<String?> Function()? pick,
) async {
  if (pick == null) throw UnsupportedError('Folder selection is missing');
  final path = await pick();
  if (path == null) return null;
  final file = File(
    '$path${Platform.pathSeparator}factory-bench-${DateTime.now().microsecondsSinceEpoch}.$format',
  );
  await file.create(exclusive: true);
  await file.writeAsString(content, flush: true);
  return 'Stored under ${file.path}';
}
