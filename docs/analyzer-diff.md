# Compare Dart Diagnosis through Two Commits

`dart run packages/factory_cli/bin/factory.dart analyzer-diff base.json head.json` reads two local JSON files. The list diagnostics contains the messages from an analyzer export. Before comparing for each version commit, root and add the source text used as sources. The optional changedLines are based row numbers of the new version.

```json
{
  "commit": "abc123",
  "root": "/app",
  "sources": {"lib/main.dart": "😀x"},
  "changedLines": {"lib/main.dart": [1]},
  "diagnostics": [{
    "severity": "WARNING",
    "code": "DEPRECATED_MEMBER_USE",
    "location": {
      "file": "/app/lib/main.dart",
      "range": {
        "start": {"offset": 2, "line": 1, "column": 3},
        "end": {"offset": 3, "line": 1, "column": 4}
      }
    }
  }]
}
```

The comparison uses path, code, severity, text section and message for each reference point. Delayed lines alone do not produce a new finding. Same messages are compared with their frequency. Missing sources are under unavailable and make it difficult to assign. Files with endings .g.dart, .freezed.dart and .gr.dart Counting separately. The output does not contain any source text. The input files may contain confidential code and should remain local.

The CLI does not start an analyzer. It does not check conditional import and does not replace symbol resolution.
