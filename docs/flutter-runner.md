# Check a Flutter candidate locally

Run from the SoftwareFactory root. Select a trusted local Git repository, a full commit and the absolute path to the Flutter executable. The runner creates a temporary clone. Tests and builds run with your user permissions. Inspect all code before supplying the final `--trusted` flag.

## Web

```bash
dart run packages/factory_cli/bin/factory.dart lab-run ../demo "$(git -C ../demo rev-parse HEAD)" /opt/flutter/bin/flutter --target web --trusted > web.json
```

## Windows

```powershell
$commit = git -C ..\demo rev-parse HEAD
dart run packages/factory_cli/bin/factory.dart lab-run ..\demo $commit C:\flutter\bin\flutter.bat --target windows --trusted > windows.json
```

Use `--package apps/demo` to select a subproject. The default target is `checks`. Build targets include `web`, `wasm`, `windows`, `linux`, `macos`, `ios` (simulator) and `apk` (debug). Install the matching native toolchain and populate the pub cache first. Offline package resolution does not prevent builds or tests from using the network.

The runner checks the SDK, resolves dependencies, analyzes code and runs tests with coverage. Add `--integration emulator-5554` before `--trusted` to run integration tests on a designated test device. This can install and launch the app.

Check the exit status and retain the JSON report. Temporary logs and build files are removed during cleanup. Record signing and physical-device acceptance separately.
