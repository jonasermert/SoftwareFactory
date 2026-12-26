import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'repository.dart';

void _require(bool ok) {
  if (!ok) throw const FormatException('Invalid board request');
}

bool _keys(Map data, Set<String> fields) =>
    data.length == fields.length && fields.every(data.containsKey);
bool _positive(dynamic id) => id is int && id > 0;
const orderLabels = {
  'issue': 'Quell-Issue',
  'goal': 'Target',
  'scope': 'Scope',
  'criteria': 'Acceptance criteria',
  'limits': 'Boundaries',
  'tests': 'Required tests',
};
const orderSchema = 'softwarefactory.order.v1';

/// Both operator and standalone server accept the same optional switches.
bool validOrderArgs(List<String> args) {
  if (args.length < 2 ||
      !{'read', 'plan'}.contains(args.first) ||
      args[1].isEmpty ||
      args[1].startsWith('--'))
    return false;
  final flags = args.skip(2).toSet();
  return flags.length == args.length - 2 &&
      !(flags.contains('--reference') && flags.contains('--dart-engine')) &&
      flags.every(
        (flag) =>
            flag == '--board' ||
            (flag == '--dart-engine' || flag == '--reference') &&
                args.first == 'plan',
      );
}

String orderJson(dynamic data) {
  if (data is Map) {
    final keys = data.keys.cast<String>().toList()..sort();
    return '{${keys.map((key) => '${jsonEncode(key)}:${orderJson(data[key])}').join(",")}}';
  }
  if (data is List) return '[${data.map(orderJson).join(",")}]';
  return jsonEncode(data);
}

String orderHash(dynamic data) =>
    sha256.convert(utf8.encode(orderJson(data))).toString();

List<String> orderProblems(Map<String, dynamic> fields) {
  _require(_keys(fields, orderLabels.keys.toSet()));
  final errors = <String>[];
  for (final entry in orderLabels.entries) {
    final value = fields[entry.key];
    if (value is! String) throw const FormatException('Invalid factory order');
    if (entry.key == 'issue') {
      if (!RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(value))
        errors.add('Quell-Issue · positive number required');
    } else if (value.trim().isEmpty ||
        value.runes.length > 6000 ||
        value.contains('\x00')) {
      errors.add('${entry.value} · 1 until 6000 Sign required');
    }
  }
  return errors;
}

Map<String, dynamic> verifyOrder(
  dynamic doc, [
  Map<String, Map<String, dynamic>>? projects,
]) {
  if (doc is! Map<String, dynamic>)
    throw const FormatException('Invalid factory order');
  _require(
    _keys(doc, {
      'schema',
      'taskId',
      'taskRevision',
      'project',
      'repository',
      'title',
      'commit',
      'version',
      'sha256',
      ...orderLabels.keys,
    }),
  );
  _require(
    doc['schema'] == orderSchema &&
        ['taskId', 'taskRevision', 'version'].every((k) => _positive(doc[k])),
  );
  _require(
    doc['title'] is String &&
        doc['title'].trim().isNotEmpty &&
        doc['title'].trim().runes.length <= 140,
  );
  _require(
    doc['project'] is String &&
        RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(doc['project']) &&
        doc['repository'] is String &&
        validRepository(doc['repository']) &&
        doc['commit'] is String &&
        RegExp(r'^[0-9a-f]{40}$').hasMatch(doc['commit']),
  );
  _require(
    orderProblems({for (final k in orderLabels.keys) k: doc[k]}).isEmpty,
  );
  _require(doc['sha256'] == orderHash({...doc}..remove('sha256')));
  if (projects != null) {
    final profile = projects[doc['project']];
    _require(
      profile != null &&
          profile['available'] != false &&
          profile['repository'] == doc['repository'],
    );
  }
  return doc;
}
