# Minimum versions in package groups

From the factory root, run `dart run packages/factory_cli/bin/factory.dart monorepo-workers ../repo plan.json --workers 2 --sdk /opt/flutter`. Use only trusted projects with fully prepared package cache.

```json
{"shared":{"path":"packages/shared","sdk":"dart","after":[]},"mobile":{"path":"apps/mobile","sdk":"flutter","after":["shared"]}}
```

Use a prepared stable Flutter SDK with its bundled Dart SDK. Allow space for up to four concurrent Git copies. A failed package blocks its dependants. Independent packages can still finish. Per package, pub get and pub downgrade are executed with --offline in separate copies. The lowest cache-resolvable version may differ from the world's lowest version. A resolution error is separated from a test error in the resolve field. In Phase 377 the result of the minimum version sample and in phase 495 the order of the groups is checked.
