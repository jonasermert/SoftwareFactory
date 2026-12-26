# Limit Worker jobs to folders, tools and time limits

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart worker-scope input.json
```

Local pre-check of a trusted order manifest. The role rules are exclusively from the host configuration. Imported texts are not executed. The checksum binds the transfer to inputs and roles. The preview does not grant file system permissions and does not replace runtime isolation.

Example of input.json

```json
{
  "roles": {
    "plan": {
      "paths": [
        "lib"
      ],
      "tools": [
        "read"
      ],
      "timeout": 5,
      "limit": 10
    },
    "implement": {
      "paths": [
        "lib"
      ],
      "tools": [
        "write"
      ],
      "timeout": 20,
      "limit": 30
    }
  },
  "role": "plan",
  "job": "draft",
  "feature": "notes",
  "contextBudget": 100,
  "sources": [
    {
      "priority": 1,
      "cost": 10,
      "trust": "external",
      "file": "lib/design.md",
      "feature": "notes"
    }
  ],
  "calls": [
    {
      "tool": "read",
      "from": "owner",
      "files": [
        "lib/notes.dart"
      ],
      "seconds": 1,
      "cost": 1
    }
  ],
  "spent": 0,
  "elapsed": 0,
  "cursor": 0,
  "questions": [],
  "handoff": "implement"
}
```
