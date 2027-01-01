# Desolve dart imports, exports and part files per platform

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart library-map input.json
```

The file contains the sources of the selected package. Resolution does not read files outside of this list. For another goal, replace the active dart.library switches.

```json
{"files":{"lib/a.dart":"import 'stub.dart' if (dart.library.io) 'impl.dart' as repo;","lib/impl.dart":""},"packages":{"app":"lib"},"flags":["dart.library.io"],"analyzer":[["lib/a.dart","lib/impl.dart"]]}
```

Failed calls unreadable or incomplete directives. unresolved contains missing targets. analyzerOnly and staticOnly Compare an optionally provided edge list. The evaluation supports simple Boolean conditions and static URI literals. It does not replace semantic analysis.
