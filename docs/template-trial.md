# Rehearse a template upgrade

The base template and the project share the same origin in `.factory-template.json`.

```json
{"source":"notes","version":"1","generated":["lib/note.dart"]}
```

The next template records its predecessor and any renamed files.

```json
{"source":"notes","previous":"1","version":"2","generated":["lib/item.dart"],"renames":{"lib/note.dart":"lib/item.dart"}}
```

```sh
factory template-trial ../base ../notes ../next
factory template-trial ../base ../notes ../next --interactive
```

Review the reported conflicts first. Interactive mode accepts `local` or `new` per whole file. The report lists modified and deleted generated files under their original names. A successful rehearsal verifies three disposable copies representing the original, the upgrade and the rollback. It leaves the original in place.

Only add `--test` for trusted projects with Flutter on PATH. It runs `flutter test` in the before and after copies and records both exit codes. Test code has access to host resources and the package cache.

## Record the origin and export several versions

```sh
factory template-history record ../notes ../template-v1
factory template-history export ../notes ../template-v1 ../template-v2 ../template-v3 --out ../review
```

Recording requires every generated file to match the template byte for byte and creates the origin file exclusively. Export requires a continuous sequence of versions from the same source. Unresolved conflicts leave the destination absent. Use `--interactive` to decide per file.

Choose a new directory outside the sources. The verified `updated` and `rollback` copies include handwritten files. Keep them private. A rollback restores the original file contents and origin metadata. Maintain a separate backup for permissions, timestamps, Git history, build directories and local configuration such as `.env` files.
