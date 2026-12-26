# Investigate a crash locally

Use a trace and matching debug symbols from a trusted build. The local manifest contains the `build` identifier and the SHA-256 of the symbol file in `sha256`.

```sh
factory crash-rehearsal symbolize trace.txt app.symbols manifest.json build-202
factory crash-rehearsal reproduce ../repro 3.9.4 type values.json
```

The first command requires a prepared Flutter SDK. It verifies the build and symbol bytes, accepts traces up to 2 MiB and retains only indexed frames with Dart filenames and line numbers. Check filenames before sharing. Missing locations remain in `unresolved`. An unsupported debug format produces exit 2 without a partial trace.

The second command creates a new local Dart project from a JSON list of up to 64 values. The generated list retains types and order using synthetic values. It discards object keys, nested contents and original strings. Use `type` for a failed cast with a non-string first value or `index` to access the element beyond the end of the list. In the new directory, run `dart run bin/main.dart` with the selected SDK. Both examples intentionally fail.
