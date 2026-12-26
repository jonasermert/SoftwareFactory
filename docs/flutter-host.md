# Check Flutter packages on two computers

Use standalone packages without external path dependencies. Tests have your local account's rights. Choose trusted projects, put a prepared stable Flutter SDK on PATH and keep reports outside the package directories. The runner works on temporary copies, excludes generated directories and rejects links in the remaining input. Pub resolves offline by default. Use `--allow-pub-download` only when network access for dependency resolution is appropriate.

```sh
factory flutter-host host-a examples/widget_gallery examples/http_contract --out host-a.json
factory flutter-host host-b examples/widget_gallery examples/http_contract --baseline host-a.json --out host-b.json
```

Run the second command on the other computer after transferring the first report. Each report needs a new filename. The Dart command also accepts existing JSON baselines from the former Python host comparison tool. An exit code of 1 means at least one package failed. Check the first unsuccessful stage in its report.

Each package needs matching source hashes, identical Flutter and Dart versions, and both test stages to pass before the report includes timing deltas. A host label cannot prove independent hardware. A report grants no release approval.
