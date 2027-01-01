part of '../../lab.dart';

_Map _apiSnapshot(_Map spec) {
  final result = _openApi(spec);
  final _Map resolution = result['resolution'];
  return {
    ...result,
    'digest': _digestJson(spec),
    'incomplete': [
      for (final entry in resolution.entries)
        if (['cycle', 'depth', 'external', 'missing'].contains(entry.value))
          entry.key,
      ...result['external'],
    ],
  };
}

Map<String, _Map> _apiFields(_Map document) {
  final fields = <String, _Map>{};
  for (final model in _entries(
    document['components']?['schemas'] ?? <String, dynamic>{},
  )) {
    final List required = model.value['required'] ?? [];
    for (final e in _entries(
      model.value['properties'] ?? <String, dynamic>{},
    )) {
      final type = e.value['type'];
      final types = type is String ? {type} : _strings(type ?? []).toSet();
      fields['${model.key}.${e.key}'] = {
        'required': required.contains(e.key),
        'nullable': e.value['nullable'] == true || types.contains('null'),
        'types': types.where((t) => t != 'null').sorted(),
        'enum': e.value['enum'],
      };
    }
  }
  return fields;
}

_Map apiCompatibility(_Map data) {
  _check((data['environment'] as String).trim().isNotEmpty);
  final left = _apiFields(data['previous']),
      right = _apiFields(data['current']);
  final changes = <_Map>[];
  for (final key in {...left.keys, ...right.keys}.sorted()) {
    final before = left[key], after = right[key];
    if (_equal.equals(before, after)) continue;
    final List? oldValues = before?['enum'], newValues = after?['enum'];
    changes.add({
      'field': key,
      'before': before,
      'after': after,
      'removedValues': [
        if (oldValues != null && newValues != null)
          for (final v in oldValues)
            if (!newValues.any((x) => _equal.equals(v, x))) v,
      ],
      'consumers': data['consumers']?[key] ?? [],
    });
  }
  final seen = <Object?, String>{};
  for (final delivery in data['deliveries'] ?? []) {
    final [operation, payload] = delivery as List;
    final content = _jsonText(payload);
    _check(
      seen.putIfAbsent(operation, () => content) == content,
      'different request for same operation',
    );
  }
  return {
    'environment': data['environment'],
    'previous': _apiSnapshot(data['previous']),
    'current': _apiSnapshot(data['current']),
    'changes': changes,
    'ids': _api(296, {'pages': data['pages'] ?? []}),
    'uniqueDeliveries': seen.length,
  };
}

/// Canonical bytes approved for the trusted, local generator. Do not fetch
/// references or pass an input URI to the tool.
List<int> generatorSchema(_Map schema) {
  _check(
    schema['openapi'].toString().startsWith('3.') && schema['paths'] is _Map,
    'OpenAPI 3 JSON',
  );
  void local(Object? node) {
    if (node is Map) {
      if (node.containsKey(r'$ref')) {
        final value = node[r'$ref'];
        _check(
          value is String && value.startsWith('#/'),
          'local references only',
        );
      }
      node.values.forEach(local);
    } else if (node is List) {
      node.forEach(local);
    }
  }

  local(schema);
  return utf8.encode(_jsonText(schema));
}
