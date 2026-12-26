# Evaluate PR dependencies, check runs and status contexts on the current commit

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart github-review-state input.json
```

For a local comparison, the current PR version, base, predecessor and already adjusted test results are passed. Check Runs and Classic Status Contexts Keep Separate Names. sequence is an ascending event number. Jobs without started steps are shown separately. The PR description only uses successful tests on the current commit. The tool does not transfer data to GitHub.

Example of input.json

```json
{
  "main": "main",
  "issue": {
    "base": {
      "title": "old"
    },
    "local": {
      "title": "new"
    },
    "remote": {
      "title": "other"
    },
    "component": "ui",
    "signature": "x",
    "candidates": [
      [
        99,
        "new",
        "ui",
        "x"
      ]
    ]
  },
  "prs": {
    "a": {
      "head": "123",
      "reviewed": "old",
      "base": "main",
      "commits": [
        "123"
      ],
      "after": [],
      "merged": false,
      "required": [
        "checks/test",
        "statuses/test"
      ],
      "checks": [
        {
          "name": "test",
          "sequence": 1,
          "sha": "123",
          "state": "failure",
          "steps": []
        }
      ],
      "statuses": [
        {
          "name": "test",
          "sequence": 2,
          "sha": "123",
          "state": "success"
        }
      ],
      "tests": [
        {
          "sha": "old",
          "exit": 0,
          "command": "old test"
        }
      ]
    }
  }
}
```
