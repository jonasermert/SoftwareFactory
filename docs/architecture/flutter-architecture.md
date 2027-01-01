# Check packet limits and indirect dependencies across multiple Flutter modules

In the root directory of the factory.

```sh
dart run tools/checks/module_rules.dart input.json --check
```

For layers, specify the package names as module boundaries. dependencies contains direct dependencies per package. allowed specifies the permissible target layers, including via intermediate steps. The output contains a shortest path per violation. For the next check, copy baseline and edges into baseline and previousEdges. Exceptions need from, to, platform, owner, reason and until.

Example of input.json

```json
{
  "date": "2026-01-01",
  "platform": "ios",
  "layers": {
    "app": "ui",
    "api": "contract",
    "db": "storage"
  },
  "dependencies": {
    "app": [
      "api"
    ],
    "api": [
      "db"
    ]
  },
  "allowed": {
    "ui": [
      "contract"
    ],
    "contract": [
      "storage"
    ],
    "storage": []
  }
}
```

## Local editor

Open [Layer rules](../tools/layers.html) in a browser. It works without a backend. Import a JSON file, toggle the permitted directions, then save rules.json. Reset restores the last successful import. The command above exits 1 for new violations, 2 for invalid input and 0 for a matching baseline.

The standalone page contains generated JavaScript from Dart. Change tools/web/layers_web.dart or tools/layers.template.html and rebuild with dart run tools/web/build_layers.dart. The builder pins a content security policy hash for the inline program. Run dart run tools/web/build_layers.dart --check with the pinned SDK to detect stale output.

Run `dart run packages/factory_browser/bin/check_layer_editor.dart` at the workspace root to check the generated editor in Chromium. Set `FACTORY_PROBE_CHROMIUM` to an installed executable or `bundled` to use the browser installed by Dart Playwright. The test serves the artifact through request interception, checks the downloaded rules and reloads them. Both malformed and oversized imports must preserve the previous reset point.
