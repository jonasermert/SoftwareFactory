# Flutter Web in two variants

Run for a trusted local Flutter project with pre-heated package cache and Wasm-enabled SDK in the factory directory.

```sh
dart run packages/factory_cli/bin/factory.dart web-pair ../app ../comparison /path/to/flutter/bin/flutter --base /demo/ --profile --trusted
```

Without --profile, release builds are created. The command uses the current commit. Local, not yet checked-in files are not taken over. The js and wasm directories contain the two builds. manifest.json contains the checksums and commands. If an entry point is missing, no variant is output as a finished pair. Browser checking is done separately.
