# Divide independent pull requests into conflict-free test rounds

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart integration-waves input.json
```

Per candidate path ranges, actually modified files, contract identifiers, responsible parties, commit and specify predecessors. Overlapping folders and joint contracts end up in different rounds. Derogations shall be assigned to the competent group. The output plans the integration and does not perform git merges or tests.

Example of input.json

```json
{
  "merged": [],
  "tasks": {
    "a": {
      "scope": [
        "lib/a"
      ],
      "files": [
        "lib/a/view.dart"
      ],
      "head": "a",
      "owner": "mobile",
      "contracts": [
        "notes-v1"
      ],
      "after": []
    },
    "b": {
      "scope": [
        "lib/b"
      ],
      "files": [
        "lib/b/view.dart"
      ],
      "head": "b",
      "owner": "mobile",
      "contracts": [],
      "after": []
    },
    "c": {
      "scope": [
        "lib/c"
      ],
      "files": [
        "lib/c/view.dart"
      ],
      "head": "c",
      "owner": "mobile",
      "contracts": [
        "notes-v1"
      ],
      "after": []
    }
  }
}
```
